rule = {
  matches = {
    {
      { "node.name", "matches", "alsa_output.*" },
    },
  },
  apply_properties = {
    ["api.alsa.period-size"] = 960,
    ["api.alsa.period-num"] = 4,
    ["audio.rate"] = 48000,
    ["audio.channels"] = 2,
    ["audio.format"] = "S16LE",
  },
}
table.insert(alsa_monitor.rules, rule)
