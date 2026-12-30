// SPDX-License-Identifier: GPL-2.0-only
/*
 * Mainline ASoC codec driver for Maxim MAX98512 Dual Smart Speaker Amplifier
 * (Samsung Galaxy S9 / S9+ AKG Stereo Speakers on QUATERNARY_MI2S_RX)
 */

#include <linux/delay.h>
#include <linux/i2c.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/of.h>
#include <linux/regmap.h>
#include <sound/pcm.h>
#include <sound/pcm_params.h>
#include <sound/soc.h>
#include <sound/tlv.h>

#define MAX98512_R0018_PCM_RX_EN_A		0x0018
#define MAX98512_R001A_PCM_TX_EN_A                     0x001A
#define MAX98512_R001C_PCM_TX_HIZ_CTRL_A	0x001C
#define MAX98512_R001D_PCM_TX_HIZ_CTRL_B	0x001D
#define MAX98512_R001E_PCM_TX_CH_SRC_A                 0x001E
#define MAX98512_R001F_PCM_TX_CH_SRC_B                 0x001F
#define MAX98512_R0020_PCM_MODE_CFG		0x0020
#define MAX98512_R0021_PCM_MASTER_MODE		0x0021
#define MAX98512_R0022_PCM_CLK_SETUP		0x0022
#define MAX98512_R0023_PCM_SR_SETUP1		0x0023
#define MAX98512_R0024_PCM_SR_SETUP2		0x0024
#define MAX98512_R0025_PCM_TO_SPK_MONOMIX_A	0x0025
#define MAX98512_R0026_PCM_TO_SPK_MONOMIX_B	0x0026
#define MAX98512_R0034_PDM_RX_CTRL		0x0034
#define MAX98512_R0035_AMP_VOL_CTRL		0x0035
#define MAX98512_R0036_AMP_DSP_CFG		0x0036
#define MAX98512_R0038_AMP_EN			0x0038
#define MAX98512_R0039_SPK_SRC_SEL		0x0039
#define MAX98512_R003A_SPK_GAIN			0x003A
#define MAX98512_R003C_MEAS_EN			0x003C
#define MAX98512_R003D_MEAS_DSP_CFG		0x003D
#define MAX98512_R003E_BOOST_CTRL0		0x003E
#define MAX98512_R003F_BOOST_CTRL3		0x003F
#define MAX98512_R0040_BOOST_CTRL1		0x0040
#define MAX98512_R0041_MEAS_ADC_CFG                    0x0041
#define MAX98512_R0042_MEAS_ADC_BASE_MSB               0x0042
#define MAX98512_R0043_MEAS_ADC_BASE_LSB               0x0043
#define MAX98512_R0044_ADC_CH0_DIVIDE                  0x0044
#define MAX98512_R0045_ADC_CH1_DIVIDE                  0x0045
#define MAX98512_R0046_ADC_CH2_DIVIDE                  0x0046
#define MAX98512_R0047_ADC_CH0_FILT_CFG                0x0047
#define MAX98512_R0048_ADC_CH1_FILT_CFG                0x0048
#define MAX98512_R0049_ADC_CH2_FILT_CFG                0x0049
#define MAX98512_R004E_SQUELCH			0x004E
#define MAX98512_R0050_BROWNOUT_EN                     0x0050
#define MAX98512_R0053_BROWNOUT_LVL_HOLD               0x0053
#define MAX98512_R0058_BROWNOUT_LVL1_THRESH            0x0058
#define MAX98512_R0059_BROWNOUT_LVL2_THRESH            0x0059
#define MAX98512_R005A_BROWNOUT_LVL3_THRESH            0x005A
#define MAX98512_R005C_BROWNOUT_THRESH_HYSTERYSIS      0x005C
#define MAX98512_R005D_BROWNOUT_AMP_LIMITER_ATK_REL    0x005D
#define MAX98512_R0070_BROWNOUT_LVL1_CUR_LIMIT         0x0070
#define MAX98512_R0071_BROWNOUT_LVL1_AMP1_CTRL1        0x0071
#define MAX98512_R0072_BROWNOUT_LVL1_AMP1_CTRL2        0x0072
#define MAX98512_R0073_BROWNOUT_LVL1_AMP1_CTRL3        0x0073
#define MAX98512_R0074_BROWNOUT_LVL2_CUR_LIMIT         0x0074
#define MAX98512_R0075_BROWNOUT_LVL2_AMP1_CTRL1        0x0075
#define MAX98512_R0076_BROWNOUT_LVL2_AMP1_CTRL2        0x0076
#define MAX98512_R0077_BROWNOUT_LVL2_AMP1_CTRL3        0x0077
#define MAX98512_R0078_BROWNOUT_LVL3_CUR_LIMIT         0x0078
#define MAX98512_R0079_BROWNOUT_LVL3_AMP1_CTRL1        0x0079
#define MAX98512_R007A_BROWNOUT_LVL3_AMP1_CTRL2        0x007A
#define MAX98512_R007B_BROWNOUT_LVL3_AMP1_CTRL3        0x007B
#define MAX98512_R007C_BROWNOUT_LVL4_CUR_LIMIT         0x007C
#define MAX98512_R007D_BROWNOUT_LVL4_AMP1_CTRL1        0x007D
#define MAX98512_R0080_ENV_TRACK_VOUT_HEADROOM	0x0080
#define MAX98512_R0084_ENV_TRACK_CTRL		0x0084
#define MAX98512_R0085_ENV_TRACK_BOOST_VOUT_READ	0x0085
#define MAX98512_R0086_BOOST_BYPASS_1		0x0086
#define MAX98512_R0087_BOOST_BYPASS_2		0x0087
#define MAX98512_R0088_BOOST_BYPASS_3		0x0088
#define MAX98512_R0400_GLOBAL_SHDN		0x0400
#define MAX98512_R0401_SOFT_RESET		0x0401
#define MAX98512_R0402_REV_ID			0x0402

#define MAX98512B_R0500_GLOBAL_SHDN		0x0500
#define MAX98512B_R0501_SOFT_RESET		0x0501
#define MAX98512B_R0600_REV_ID			0x0600

/* Samsung excludes code 0x7f, but all seven volume bits must be updated. */
#define MAX98512_VOL_MAX			0x7e

#define MAX98512_REV_ID_MIN			0x40

struct max98512_priv {
	struct device *dev;
	struct regmap *regmap_l;
	struct regmap *regmap_r;
	bool rev_b_l;
	bool rev_b_r;
	struct mutex lock;
	unsigned int vol_l;
	unsigned int vol_r;
	unsigned int gain_l;
	unsigned int gain_r;
	unsigned int spk_mode; /* 0=Stereo, 1=Bottom(R), 2=Top(L) */
};

static bool allow_playback = true;
module_param(allow_playback, bool, 0444);
MODULE_PARM_DESC(allow_playback, "Permit stereo speaker playback");

/* Local measurement only. Never drive SD0 without a capture DAI. */
static bool measure_vi;
module_param(measure_vi, bool, 0444);
MODULE_PARM_DESC(measure_vi, "Measure voltage/current while playing (no DSM TX)");

static unsigned int max98512_remap(unsigned int reg, bool rev_b)
{
	if (!rev_b)
		return reg;
	if (reg >= 0x0020 && reg <= 0x0028)
		return reg + 3;
	if (reg >= 0x002B && reg <= 0x004C)
		return reg + 1;
	if (reg >= 0x004F && reg <= 0x0053)
		return reg + 2;
	if (reg >= 0x0058 && reg <= 0x005F)
		return reg - 2;
	if (reg >= 0x0070 && reg <= 0x007F)
		return reg - 18;
	if (reg >= 0x0080 && reg <= 0x008D)
		return reg - 13;
	if (reg == MAX98512_R0400_GLOBAL_SHDN)
		return MAX98512B_R0500_GLOBAL_SHDN;
	if (reg == MAX98512_R0401_SOFT_RESET)
		return MAX98512B_R0501_SOFT_RESET;
	if (reg == MAX98512_R0402_REV_ID)
		return MAX98512B_R0600_REV_ID;
	return reg;
}

static int max98512_pair(struct max98512_priv *p, unsigned int reg,
			 unsigned int mask, unsigned int l, unsigned int r)
{
	unsigned int a = max98512_remap(reg, p->rev_b_l);
	unsigned int b = max98512_remap(reg, p->rev_b_r);
	int left, right;

	left = mask == 0xff ? regmap_write(p->regmap_l, a, l) :
		regmap_update_bits(p->regmap_l, a, mask, l);
	right = mask == 0xff ? regmap_write(p->regmap_r, b, r) :
		regmap_update_bits(p->regmap_r, b, mask, r);
	if (left || right)
		dev_err(p->dev, "register %#x failed L=%d R=%d\n", reg, left, right);
	return left ? left : right;
}

static int max98512_off(struct max98512_priv *p)
{
	int ret, amp, vi;

	ret = max98512_pair(p, MAX98512_R0400_GLOBAL_SHDN, BIT(0), 0, 0);
	amp = max98512_pair(p, MAX98512_R0038_AMP_EN, BIT(0), 0, 0);
	vi = max98512_pair(p, MAX98512_R003C_MEAS_EN, 3, 0, 0);
	usleep_range(15000, 16000);
	return ret ?: amp ?: vi;
}

static void max98512_power_down(void *arg)
{
	max98512_off(arg);
}

static int max98512_init_regs(struct max98512_priv *p)
{
	static const struct {
		u16 reg;
		u8 mask, l, r;
	} seq[] = {
		{ MAX98512_R003C_MEAS_EN, 0x03, 0, 0 },
		{ MAX98512_R001C_PCM_TX_HIZ_CTRL_A, 0xff, 0xff, 0xff },
		{ MAX98512_R001D_PCM_TX_HIZ_CTRL_B, 0xff, 0xff, 0xff },
		{ MAX98512_R001A_PCM_TX_EN_A, 0xff, 0, 0 },
		/* Rev A: interleaved V/I, slot 0 left and slot 1 right. */
		{ MAX98512_R001E_PCM_TX_CH_SRC_A, 0xff, 0, 0x11 },
		{ MAX98512_R001F_PCM_TX_CH_SRC_B, 0x20, 0x20, 0x20 },
		{ MAX98512_R0021_PCM_MASTER_MODE, 0x03, 0, 0 },
		{ MAX98512_R0020_PCM_MODE_CFG, 0xfc, 0x40, 0x40 },
		{ MAX98512_R0022_PCM_CLK_SETUP, 0x0f, 2, 2 },
		{ MAX98512_R0023_PCM_SR_SETUP1, 0x0f, 8, 8 },
		{ MAX98512_R0024_PCM_SR_SETUP2, 0xff, 0x85, 0x85 },
		{ MAX98512_R0039_SPK_SRC_SEL, 3, 0, 0 },
		{ MAX98512_R0034_PDM_RX_CTRL, 0xff, 0, 0 },
		{ MAX98512_R0036_AMP_DSP_CFG, 0xff, 1, 1 },
		{ MAX98512_R003D_MEAS_DSP_CFG, 0xff, 0xf7, 0xf7 },
		{ MAX98512_R003E_BOOST_CTRL0, 0xff, 0x1c, 0x1c },
		{ MAX98512_R0040_BOOST_CTRL1, 0xff, 0x3e, 0x3e },
		{ MAX98512_R003F_BOOST_CTRL3, 0xff, 1, 1 },
		/* Samsung ADC and brownout limiter defaults, with the outputs off. */
		{ MAX98512_R0041_MEAS_ADC_CFG, 0xff, 0x07, 0x07 },
		{ MAX98512_R0042_MEAS_ADC_BASE_MSB, 0xff, 0x00, 0x00 },
		{ MAX98512_R0043_MEAS_ADC_BASE_LSB, 0xff, 0x0b, 0x0b },
		{ MAX98512_R0044_ADC_CH0_DIVIDE, 0xff, 0x02, 0x02 },
		{ MAX98512_R0045_ADC_CH1_DIVIDE, 0xff, 0x02, 0x02 },
		{ MAX98512_R0046_ADC_CH2_DIVIDE, 0xff, 0x02, 0x02 },
		{ MAX98512_R0047_ADC_CH0_FILT_CFG, 0xff, 0x0c, 0x0c },
		{ MAX98512_R0048_ADC_CH1_FILT_CFG, 0xff, 0x0c, 0x0c },
		{ MAX98512_R0049_ADC_CH2_FILT_CFG, 0xff, 0x0c, 0x0c },
		{ MAX98512_R004E_SQUELCH, 0xff, 0x10, 0x10 },
		{ MAX98512_R0050_BROWNOUT_EN, 0xff, 0x07, 0x07 },
		{ MAX98512_R0053_BROWNOUT_LVL_HOLD, 0xff, 0xff, 0xff },
		{ MAX98512_R0058_BROWNOUT_LVL1_THRESH, 0xff, 0xa0, 0xa0 },
		{ MAX98512_R0059_BROWNOUT_LVL2_THRESH, 0xff, 0x30, 0x30 },
		{ MAX98512_R005A_BROWNOUT_LVL3_THRESH, 0xff, 0x10, 0x10 },
		{ MAX98512_R005C_BROWNOUT_THRESH_HYSTERYSIS, 0xff, 0x0f, 0x0f },
		{ MAX98512_R005D_BROWNOUT_AMP_LIMITER_ATK_REL, 0xff, 0x76, 0x76 },
		{ MAX98512_R0070_BROWNOUT_LVL1_CUR_LIMIT, 0xff, 0x3e, 0x3e },
		{ MAX98512_R0071_BROWNOUT_LVL1_AMP1_CTRL1, 0xff, 0x06, 0x06 },
		{ MAX98512_R0072_BROWNOUT_LVL1_AMP1_CTRL2, 0xff, 0x00, 0x00 },
		{ MAX98512_R0073_BROWNOUT_LVL1_AMP1_CTRL3, 0xff, 0x00, 0x00 },
		{ MAX98512_R0074_BROWNOUT_LVL2_CUR_LIMIT, 0xff, 0x3e, 0x3e },
		{ MAX98512_R0075_BROWNOUT_LVL2_AMP1_CTRL1, 0xff, 0x09, 0x09 },
		{ MAX98512_R0076_BROWNOUT_LVL2_AMP1_CTRL2, 0xff, 0x00, 0x00 },
		{ MAX98512_R0077_BROWNOUT_LVL2_AMP1_CTRL3, 0xff, 0x00, 0x00 },
		{ MAX98512_R0078_BROWNOUT_LVL3_CUR_LIMIT, 0xff, 0x3e, 0x3e },
		{ MAX98512_R0079_BROWNOUT_LVL3_AMP1_CTRL1, 0xff, 0x0c, 0x0c },
		{ MAX98512_R007A_BROWNOUT_LVL3_AMP1_CTRL2, 0xff, 0x00, 0x00 },
		{ MAX98512_R007B_BROWNOUT_LVL3_AMP1_CTRL3, 0xff, 0x00, 0x00 },
		{ MAX98512_R007C_BROWNOUT_LVL4_CUR_LIMIT, 0xff, 0x00, 0x00 },
		{ MAX98512_R007D_BROWNOUT_LVL4_AMP1_CTRL1, 0xff, 0x00, 0x00 },
		{ MAX98512_R0080_ENV_TRACK_VOUT_HEADROOM, 0xff, 0x0a, 0x0a },
		{ MAX98512_R0084_ENV_TRACK_CTRL, 0xff, 1, 1 },
		{ MAX98512_R0085_ENV_TRACK_BOOST_VOUT_READ, 0xff, 0x10, 0x10 },
		{ MAX98512_R0086_BOOST_BYPASS_1, 0xff, 5, 5 },
	};
	int ret, i;

	ret = max98512_pair(p, MAX98512_R0401_SOFT_RESET, 0xff, 1, 1);
	if (ret)
		return ret;
	usleep_range(5000, 6000);
	ret = max98512_off(p);
	if (ret)
		return ret;
	for (i = 0; i < ARRAY_SIZE(seq); i++) {
		ret = max98512_pair(p, seq[i].reg, seq[i].mask, seq[i].l, seq[i].r);
		if (ret)
			return ret;
	}
	ret = max98512_pair(p, MAX98512_R0087_BOOST_BYPASS_2, 0xff,
			    p->rev_b_l ? 0 : 2, p->rev_b_r ? 0 : 2);
	if (ret)
		return ret;
	return max98512_pair(p, MAX98512_R0088_BOOST_BYPASS_3, 0xff, 1, 1);
}

static int max98512_dai_set_fmt(struct snd_soc_dai *dai, unsigned int fmt)
{
	if ((fmt & SND_SOC_DAIFMT_FORMAT_MASK) != SND_SOC_DAIFMT_I2S ||
	    (fmt & SND_SOC_DAIFMT_INV_MASK) != SND_SOC_DAIFMT_NB_NF ||
	    (fmt & SND_SOC_DAIFMT_CLOCK_PROVIDER_MASK) != SND_SOC_DAIFMT_BC_FC)
		return -EINVAL;
	return 0;
}

static int max98512_dai_hw_params(struct snd_pcm_substream *substream,
				  struct snd_pcm_hw_params *params,
				  struct snd_soc_dai *dai)
{
	if (!allow_playback)
		return -EPERM;
	if (params_format(params) != SNDRV_PCM_FORMAT_S16_LE ||
	    params_rate(params) != 48000 || params_channels(params) != 2)
		return -EINVAL;
	return 0;
}

static int max98512_dai_mute_stream(struct snd_soc_dai *dai, int mute, int stream)
{
	struct max98512_priv *p = snd_soc_component_get_drvdata(dai->component);
	bool l, r;
	int ret;

	if (stream != SNDRV_PCM_STREAM_PLAYBACK)
		return 0;
	guard(mutex)(&p->lock);
	if (mute)
		return max98512_off(p);
	if (!allow_playback)
		return -EPERM;

	l = p->spk_mode != 1;
	r = p->spk_mode != 2;
	ret = max98512_pair(p, MAX98512_R003A_SPK_GAIN, 7, p->gain_l, p->gain_r);
	if (!ret)
		ret = max98512_pair(p, MAX98512_R0035_AMP_VOL_CTRL, 0x7f, p->vol_l, p->vol_r);
	if (!ret)
		ret = max98512_pair(p, MAX98512_R003C_MEAS_EN, 3,
				    measure_vi && l ? 3 : 0, measure_vi && r ? 3 : 0);
	if (!ret)
		ret = max98512_pair(p, MAX98512_R0087_BOOST_BYPASS_2, 0xff,
				    p->rev_b_l ? 0 : 2, p->rev_b_r ? 0 : 2);
	if (!ret)
		ret = max98512_pair(p, MAX98512_R0018_PCM_RX_EN_A, 0xff, 1, 2);
	if (!ret)
		ret = max98512_pair(p, MAX98512_R0025_PCM_TO_SPK_MONOMIX_A, 0xff, 0, 0x41);
	if (!ret)
		ret = max98512_pair(p, MAX98512_R0026_PCM_TO_SPK_MONOMIX_B, 0xff, 0, 1);
	if (!ret)
		ret = max98512_pair(p, MAX98512_R0038_AMP_EN, 0xc1, 0x80 | l, 0x80 | r);
	if (!ret)
		ret = max98512_pair(p, MAX98512_R0400_GLOBAL_SHDN, 1, l, r);
	if (ret)
		max98512_off(p);
	return ret;
}

static const struct snd_soc_dai_ops max98512_dai_ops = {
	.set_fmt = max98512_dai_set_fmt,
	.hw_params = max98512_dai_hw_params,
	.mute_stream = max98512_dai_mute_stream,
	.no_capture_mute = 1,
};

static struct snd_soc_dai_driver max98512_dai[] = {
	{
		.name = "max98512-aif1",
		.playback = {
			.stream_name = "HiFi Playback",
			.channels_min = 2,
			.channels_max = 2,
			.rates = SNDRV_PCM_RATE_48000,
			.formats = SNDRV_PCM_FMTBIT_S16_LE,
		},
		.ops = &max98512_dai_ops,
	},
};

static int max98512_vol_get(struct snd_kcontrol *kcontrol, struct snd_ctl_elem_value *ucontrol)
{
	struct snd_soc_component *c = snd_kcontrol_chip(kcontrol);
	struct max98512_priv *p = snd_soc_component_get_drvdata(c);

	guard(mutex)(&p->lock);
	ucontrol->value.integer.value[0] = p->vol_l;
	ucontrol->value.integer.value[1] = p->vol_r;
	return 0;
}

static int max98512_vol_put(struct snd_kcontrol *kcontrol, struct snd_ctl_elem_value *ucontrol)
{
	struct snd_soc_component *c = snd_kcontrol_chip(kcontrol);
	struct max98512_priv *p = snd_soc_component_get_drvdata(c);
	unsigned int l = ucontrol->value.integer.value[0];
	unsigned int r = ucontrol->value.integer.value[1];
	int ret;

	guard(mutex)(&p->lock);
	if (!allow_playback)
		return -EPERM;
	if (l > MAX98512_VOL_MAX || r > MAX98512_VOL_MAX)
		return -EINVAL;
	if (l == p->vol_l && r == p->vol_r)
		return 0;
	ret = max98512_pair(p, MAX98512_R0035_AMP_VOL_CTRL, 0x7f, l, r);
	if (ret) {
		max98512_off(p);
		return ret;
	}
	p->vol_l = l;
	p->vol_r = r;
	return 1;
}

static int max98512_gain_get(struct snd_kcontrol *kcontrol, struct snd_ctl_elem_value *ucontrol)
{
	struct snd_soc_component *c = snd_kcontrol_chip(kcontrol);
	struct max98512_priv *p = snd_soc_component_get_drvdata(c);

	guard(mutex)(&p->lock);
	ucontrol->value.integer.value[0] = p->gain_l;
	ucontrol->value.integer.value[1] = p->gain_r;
	return 0;
}

static int max98512_gain_put(struct snd_kcontrol *kcontrol, struct snd_ctl_elem_value *ucontrol)
{
	struct snd_soc_component *c = snd_kcontrol_chip(kcontrol);
	struct max98512_priv *p = snd_soc_component_get_drvdata(c);
	unsigned int l = ucontrol->value.integer.value[0];
	unsigned int r = ucontrol->value.integer.value[1];
	int ret;

	guard(mutex)(&p->lock);
	if (!allow_playback)
		return -EPERM;
	if (l > 5 || r > 5)
		return -EINVAL;
	if (l == p->gain_l && r == p->gain_r)
		return 0;
	ret = max98512_pair(p, MAX98512_R003A_SPK_GAIN, 7, l, r);
	if (ret) {
		max98512_off(p);
		return ret;
	}
	p->gain_l = l;
	p->gain_r = r;
	return 1;
}

static const char *const max98512_mode_texts[] = { "Stereo", "Bottom", "Top" };
static SOC_ENUM_SINGLE_EXT_DECL(max98512_mode_enum, max98512_mode_texts);

static int max98512_mode_get(struct snd_kcontrol *kcontrol, struct snd_ctl_elem_value *ucontrol)
{
	struct snd_soc_component *c = snd_kcontrol_chip(kcontrol);
	struct max98512_priv *p = snd_soc_component_get_drvdata(c);

	guard(mutex)(&p->lock);
	ucontrol->value.enumerated.item[0] = p->spk_mode;
	return 0;
}

static int max98512_mode_put(struct snd_kcontrol *kcontrol, struct snd_ctl_elem_value *ucontrol)
{
	struct snd_soc_component *c = snd_kcontrol_chip(kcontrol);
	struct max98512_priv *p = snd_soc_component_get_drvdata(c);

	guard(mutex)(&p->lock);
	p->spk_mode = min_t(unsigned int, ucontrol->value.enumerated.item[0], 2);
	return 1;
}

static const DECLARE_TLV_DB_SCALE(max98512_vol_tlv, -1600, 25, 0);
static const DECLARE_TLV_DB_SCALE(max98512_gain_tlv, 300, 300, 0);

static const struct snd_kcontrol_new max98512_controls[] = {
	SOC_DOUBLE_EXT_TLV("MAX98512 Speaker Volume", 0, 0, 1, MAX98512_VOL_MAX, 0,
			   max98512_vol_get, max98512_vol_put, max98512_vol_tlv),
	SOC_DOUBLE_EXT_TLV("MAX98512 Analog Gain", 0, 0, 1, 5, 0,
			   max98512_gain_get, max98512_gain_put, max98512_gain_tlv),
	SOC_ENUM_EXT("MAX98512 Speaker Mode", max98512_mode_enum,
		     max98512_mode_get, max98512_mode_put),
};

static const struct snd_soc_dapm_widget max98512_dapm_widgets[] = {
	SND_SOC_DAPM_DAC("DACs", "HiFi Playback", SND_SOC_NOPM, 0, 0),
	SND_SOC_DAPM_OUTPUT("BE_OUT"),
};

static const struct snd_soc_dapm_route max98512_dapm_routes[] = {
	{ "BE_OUT", NULL, "DACs" },
};

static int max98512_component_probe(struct snd_soc_component *component)
{
	struct max98512_priv *p = snd_soc_component_get_drvdata(component);

	if (!allow_playback)
		return 0;
	return max98512_init_regs(p);
}

static const struct snd_soc_component_driver soc_component_dev_max98512 = {
	.probe = max98512_component_probe,
	.controls = max98512_controls,
	.num_controls = ARRAY_SIZE(max98512_controls),
	.dapm_widgets = max98512_dapm_widgets,
	.num_dapm_widgets = ARRAY_SIZE(max98512_dapm_widgets),
	.dapm_routes = max98512_dapm_routes,
	.num_dapm_routes = ARRAY_SIZE(max98512_dapm_routes),
	.idle_bias_on = 1,
	.use_pmdown_time = 1,
	.endianness = 1,
};

static const struct regmap_config max98512_regmap_cfg = {
	.reg_bits = 16,
	.val_bits = 8,
	.max_register = MAX98512B_R0600_REV_ID,
	.cache_type = REGCACHE_NONE,
};

static int max98512_detect_rev(struct device *dev, struct regmap *rm,
			       const char *tag, bool *rev_b)
{
	unsigned int reg = 0;
	int ret;

	ret = regmap_read(rm, MAX98512_R0402_REV_ID, &reg);
	if (ret == 0 && reg >= MAX98512_REV_ID_MIN && reg != 0xff) {
		*rev_b = false;
		dev_info(dev, "MAX98512-%s Rev A detected (0x0402=0x%02x)\n", tag, reg);
		return 0;
	}

	ret = regmap_read(rm, MAX98512B_R0600_REV_ID, &reg);
	if (ret == 0 && reg >= MAX98512_REV_ID_MIN && reg != 0xff) {
		*rev_b = true;
		dev_info(dev, "MAX98512-%s Rev B detected (0x0600=0x%02x)\n", tag, reg);
		return 0;
	}

	dev_err(dev, "MAX98512-%s detect failed (ret=%d, reg=0x%02x)\n", tag, ret, reg);
	return ret < 0 ? ret : -ENODEV;
}

static int max98512_i2c_probe(struct i2c_client *i2c)
{
	struct max98512_priv *p;
	struct i2c_client *sub;
	u32 sub_reg = 0;
	int ret;

	p = devm_kzalloc(&i2c->dev, sizeof(*p), GFP_KERNEL);
	if (!p)
		return -ENOMEM;

	p->dev = &i2c->dev;
	p->vol_l = 0x34; /* safe -3 dB start */
	p->vol_r = 0x34;
	p->gain_l = 0x03; /* +9 dB */
	p->gain_r = 0x04; /* +12 dB */
	p->spk_mode = 0;  /* Stereo */
	i2c_set_clientdata(i2c, p);

	p->regmap_l = devm_regmap_init_i2c(i2c, &max98512_regmap_cfg);
	if (IS_ERR(p->regmap_l))
		return PTR_ERR(p->regmap_l);

	ret = max98512_detect_rev(&i2c->dev, p->regmap_l, "L", &p->rev_b_l);
	if (ret)
		return ret;

	if (of_property_read_u32(i2c->dev.of_node, "maxim,sub-reg", &sub_reg) ||
	    sub_reg != 0x3a || i2c->addr != 0x39)
		return -EINVAL;

	sub = devm_i2c_new_dummy_device(&i2c->dev, i2c->adapter, sub_reg);
	if (IS_ERR(sub))
		return PTR_ERR(sub);
	p->regmap_r = devm_regmap_init_i2c(sub, &max98512_regmap_cfg);
	if (IS_ERR(p->regmap_r))
		return PTR_ERR(p->regmap_r);
	ret = max98512_detect_rev(&i2c->dev, p->regmap_r, "R", &p->rev_b_r);
	if (ret)
		return ret;

	mutex_init(&p->lock);
	ret = devm_add_action_or_reset(&i2c->dev, max98512_power_down, p);
	if (ret)
		return ret;

	return devm_snd_soc_register_component(&i2c->dev, &soc_component_dev_max98512,
					       max98512_dai, ARRAY_SIZE(max98512_dai));
}

static const struct i2c_device_id max98512_id[] = {
	{ "max98512" },
	{ }
};
MODULE_DEVICE_TABLE(i2c, max98512_id);

static const struct of_device_id max98512_of_match[] = {
	{ .compatible = "maxim,max98512" },
	{ }
};
MODULE_DEVICE_TABLE(of, max98512_of_match);

static struct i2c_driver max98512_i2c_driver = {
	.driver = {
		.name = "max98512",
		.of_match_table = max98512_of_match,
	},
	.probe = max98512_i2c_probe,
	.id_table = max98512_id,
};
module_i2c_driver(max98512_i2c_driver);

MODULE_DESCRIPTION("ALSA SoC Maxim MAX98512 Dual Smart Amplifier driver");
MODULE_LICENSE("GPL");
