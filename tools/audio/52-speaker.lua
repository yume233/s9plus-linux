-- WirePlumber 0.4, S9+ speaker PCM only. Verify the effective period in /proc/asound.
table.insert(alsa_monitor.rules, {
  matches = { { { "node.name", "equals", "alsa_output.platform-sound.HiFi__hw_S9_0__sink" } } },
  apply_properties = {
    ["api.alsa.period-size"] = 1920,
    ["api.alsa.period-num"] = 4,
    ["api.alsa.headroom"] = 480,
  },
})
