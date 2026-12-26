-- SimpleTune (vehicle side): the voices of a straight pipe.
-- Responsibility: which of the game's exhaust sounds an engine gets with an open pipe, and what
-- that sound needs in tone and level to be like a real one. Data only: exhaustVoice.lua picks and
-- starts a voice, exhaustVoiceTone.lua plays it.
--
-- The game's usual exhaust sounds are made by computer. The game (0.41) also holds recordings of
-- real engines with open pipes, but only for some engine types, and it plays them only at a
-- middle value of its muffling control: 0 and 1 are computer-made loops of the same engine.
--   * An engine type with such a recording gets it, whatever sound its car has (file, muffling). Small
--     air-cooled boxer fours don't, as the recordings are of water-cooled ones.
--   * The others keep a computer-made sound, and its tone and level are pulled towards those recordings.
--     Flat-plane V8s all get the same one of the game's two.
-- The numbers come from playing 33 of the game's 42 sounds outside the game at eight engine speeds, with
-- full load and with the throttle shut, and comparing them with the average of ten files that hold six
-- different recordings. The mean difference in tone was 5.1 dB before and 2.7 dB after. The recordings
-- themselves are 3.2 dB away from that average.

local M = {}

M.rpm = {1000, 1500, 2000, 3000, 4000, 5000, 6000, 7000} -- the columns of every row below

local openRecording = 0.35 -- the muffling at which the game plays the recording and nothing else

-- pulling: at full load, coasting: with the throttle shut. In dB:
--   low, body, edge, rasp   low shelf at 100 Hz, wide peaks at 350 and 1100 Hz, high shelf at 3200 Hz
--   level                   what makes the sound equally loud at every speed
-- A recording is a real engine already and has no tone rows.
local voices = {
  rally4 = {
    pulling = {level = {9, 8, 7, 6, 6.5, 7, 6, 5}},
    coasting = {level = {14.5, 14, 13, 12.5, 12.5, 12, 11, 10.5}},
  },
  endurance4 = {
    pulling = {level = {9, 8, 7, 6, 6.5, 7.5, 6, 4.5}},
    coasting = {level = {13, 13, 13, 12.5, 12.5, 12.5, 11.5, 10.5}},
  },
  rally5 = {isTurbo = true,
    pulling = {level = {7.5, 8, 7.5, 6.5, 6.5, 6, 5.5, 5.5}},
    coasting = {level = {14, 13.5, 14, 15.5, 15.5, 14, 12.5, 11.5}},
  },
  boxer4 = {
    pulling = {level = {7.5, 6.5, 6.5, 6.5, 6, 5, 5, 4.5}},
    coasting = {level = {17, 15.5, 14, 14, 14.5, 13, 11.5, 11}},
  },
  boxer4Big = {
    pulling = {level = {7.5, 6.5, 6.5, 6.5, 6, 6, 5.5, 5}},
    coasting = {level = {13.5, 13.5, 13, 13, 12.5, 11.5, 11, 11}},
  },
  race8 = {
    pulling = {level = {8, 7, 6, 5.5, 6, 6, 5.5, 5}},
    coasting = {level = {14, 13.5, 13, 13, 12, 11.5, 11, 10.5}},
  },
  threeA = {
    pulling = {low = {8, 5.5, 1, -4, -6.5, -7, -8, -9}, body = {1, 2, 4, 4, 3, 3, 6, 8},
      edge = {-0.5, -2.5, -3, -1, 0.5, 2, 4, 6.5}, rasp = {-9, -8.5, -6, -2, 1.5, 3.5, 4, 5},
      level = {2, 3, 4, 5, 4.5, 2.5, -0.5, -2}},
    coasting = {low = {8.5, 7, 4.5, 2.5, 0.5, -1, -3.5, -5}, body = {7.5, 7.5, 8, 6.5, 3.5, 2.5, 5.5, 8},
      edge = {-9, -9, -8.5, -8, -7.5, -7.5, -7, -6}, rasp = {-9, -9, -9, -8, -6.5, -4.5, -3.5, -3},
      level = {7.5, 7.5, 8, 8, 10, 11.5, 10, 9}},
  },
  threeB = {
    pulling = {low = {8.5, 7.5, 5.5, 2, -1.5, -5, -7.5, -8.5}, body = {6, 5.5, 5.5, 6, 6.5, 7, 8, 9},
      edge = {6.5, 5, 4.5, 4.5, 6, 7.5, 8.5, 9}, rasp = {0, 0, 0, 2, 4.5, 7.5, 9, 9.5},
      level = {0, 0, 0, -1, -1.5, -1.5, -1.5, -1.5}},
    coasting = {low = {1, 0, -2, -3.5, -5, -6.5, -8.5, -9}, body = {-3.5, -5, -6.5, -6, -4, -1, 0.5, 1},
      edge = {7.5, 8.5, 8.5, 7.5, 6, 5, 5.5, 6.5}, rasp = {0, 0.5, 2, 4.5, 6.5, 8.5, 11, 12},
      level = {14, 15, 14.5, 13, 11, 9.5, 9.5, 10}},
  },
  threeC = {
    pulling = {low = {9, 9, 7, 3.5, -0.5, -3.5, -6.5, -8.5}, body = {3, 1.5, -0.5, -2.5, -4.5, -3, 2, 5.5},
      edge = {-1.5, 0.5, 3, 6, 8, 8, 7, 7}, rasp = {-8.5, -9, -8, -5.5, -2, 1, 4, 7},
      level = {2.5, 3, 4, 4, 4, 3, 0.5, -1}},
    coasting = {low = {7.5, 7, 6.5, 6.5, 5, 1.5, -3.5, -7.5}, body = {-1.5, -3, -6, -8.5, -9, -7.5, -5, -3},
      edge = {7.5, 8, 8, 7, 5, 2, 2, 4}, rasp = {-1, 0, 0, 0, 0.5, 2, 4.5, 7},
      level = {10.5, 11.5, 13, 14, 14.5, 14.5, 13, 11}},
  },
  airCooled4 = {
    pulling = {low = {7, 2.5, -3, -6.5, -8, -6.5, -4, -1.5}, body = {8, 6, 2.5, -2, -6.5, -8.5, -9, -9},
      edge = {8.5, 9, 9, 9, 9, 9, 9, 9}, rasp = {-6, -5.5, -4, -1, 3, 6.5, 8, 8},
      level = {0.5, 2.5, 4, 5.5, 7.5, 8, 7.5, 7.5}},
    coasting = {low = {-6.5, -7, -6.5, -6, -5, -3.5, -1.5, 0}, body = {5, 3.5, 1, -2.5, -7, -8.5, -7.5, -7},
      edge = {9, 9, 9, 8.5, 9, 7.5, 3.5, -1}, rasp = {11.5, 10, 7, 4, 3, 4, 6.5, 9},
      level = {13.5, 13, 13.5, 14.5, 14, 13, 13, 12.5}},
  },
  inline6 = {
    pulling = {low = {7, 8, 7.5, 5.5, 2.5, 0.5, -0.5, -1}, body = {8.5, 6.5, 4, 1, 0, 0.5, 1.5, 1.5},
      edge = {-4, -3, -0.5, 1.5, 2, 2, 2.5, 3}, rasp = {-9, -8.5, -6, -2.5, 1, 3, 4, 4},
      level = {-0.5, 0.5, 1.5, 2.5, 3, 2.5, 2, 1.5}},
    coasting = {low = {9, 9, 9, 7.5, 5, 2.5, 1, 0}, body = {9, 9, 8.5, 6.5, 5, 4.5, 5.5, 7},
      edge = {-9, -7.5, -4.5, -1, 1.5, 1.5, -1, -4}, rasp = {-9, -9, -9, -8, -6.5, -5, -4.5, -5},
      level = {8, 7.5, 7, 7, 6.5, 6, 6.5, 8}},
  },
  v6 = {
    pulling = {low = {-2.5, -2, -1.5, -1, -0.5, -0.5, 0, 0}, body = {-6, -7.5, -9, -9, -8, -5, 0.5, 4.5},
      edge = {4, 3, 1, -1, -0.5, 1, 3.5, 5.5}, rasp = {-0.5, -1.5, -1.5, 0.5, 2.5, 2, -0.5, -2.5},
      level = {8, 8.5, 9.5, 10.5, 10.5, 7.5, 2.5, -0.5}},
    coasting = {low = {6, 3, 1, 0.5, 0.5, 0.5, 0.5, 0.5}, body = {8, 8, 5.5, 2.5, 1, 2, 4, 5.5},
      edge = {-9, -7.5, -4.5, -2, -1, -1, -2.5, -4.5}, rasp = {-7, -6.5, -6, -5, -4, -4, -5, -5.5},
      level = {8, 8, 9, 10.5, 10.5, 9, 8.5, 8.5}},
  },
  boxer6 = {
    pulling = {low = {9, 8.5, 7, 4.5, 2.5, 1, 0.5, 0.5}, body = {9, 9, 9, 8.5, 7.5, 6, 5, 4.5},
      edge = {-9, -9, -9, -8, -6, -4.5, -4.5, -5.5}, rasp = {2, -2, -3.5, -1, 1.5, 3.5, 4.5, 4.5},
      level = {1.5, 3, 5.5, 6, 5.5, 5.5, 5, 5}},
    coasting = {low = {-4, -4, -2, 0.5, 2, 2, 2, 2}, body = {9, 8.5, 6, 3, 0, -1, 1, 4},
      edge = {-9, -7.5, -6.5, -6.5, -6.5, -7, -8.5, -9}, rasp = {-8.5, -7.5, -5, -2.5, -0.5, 1, 1, 0},
      level = {12, 11, 11.5, 14, 15.5, 16, 15, 12}},
  },
  flatPlane8 = {
    pulling = {low = {8.5, 7.5, 5.5, 3.5, 1, 0, -0.5, -0.5}, body = {7.5, 6, 4, 4, 4.5, 4.5, 4.5, 5},
      edge = {-6, -1.5, 1.5, 2, 2.5, 3.5, 4, 3}, rasp = {-8.5, -7, -5, -2, 0.5, 1.5, 2, 1.5},
      level = {3, 3, 3.5, 3, 2.5, 2.5, 1.5, 1}},
    coasting = {low = {8.5, 7.5, 6, 3.5, 1.5, 0.5, 0, -0.5}, body = {9, 8.5, 7.5, 6, 4.5, 3.5, 4, 5},
      edge = {-8, -5, 0, 4.5, 6.5, 6.5, 4, 1}, rasp = {-9, -9, -8.5, -7, -5.5, -4, -3, -2},
      level = {10.5, 9.5, 7.5, 6.5, 6, 7, 8, 9}},
  },
  v10 = {
    pulling = {low = {-0.5, -0.5, -0.5, -0.5, 0, 0, 0, 0}, body = {-0.5, -1, -1.5, -2, -1.5, 0, 2.5, 5},
      edge = {-3, -3.5, -3.5, -1.5, 1, 1, 0.5, 0.5}, rasp = {-9, -8.5, -7.5, -4.5, -1.5, 0.5, 1.5, 1.5},
      level = {4, 5.5, 7.5, 7.5, 5.5, 4, 3, 2}},
    coasting = {low = {9, 8.5, 6.5, 4, 1.5, 0.5, 0, -0.5}, body = {4.5, 4.5, 4, 2.5, 1.5, 1, 2, 4},
      edge = {-6.5, -3.5, 0, 1.5, 1, 1, 1, 2.5}, rasp = {-9, -9, -8.5, -7.5, -6, -4, -2.5, -2},
      level = {7.5, 11, 11.5, 11.5, 11.5, 11, 9, 7}},
  },
  v12 = {
    pulling = {low = {1.5, 0.5, 0, -0.5, 0, 0, 0, 0}, body = {8.5, 7.5, 6, 4.5, 3.5, 3, 4, 4.5},
      edge = {-5, -5.5, -4.5, -3.5, -3, -1.5, 0, 0.5}, rasp = {3.5, 3, 2, 2, 2, 1.5, -0.5, -1.5},
      level = {1.5, 1.5, 3.5, 5.5, 5.5, 4.5, 4, 3}},
    coasting = {low = {-1, -1.5, -1.5, -1, -0.5, 0, 0, 0}, body = {9, 7.5, 5, 2.5, 2, 4.5, 7.5, 9},
      edge = {-2.5, 0.5, 2, 2, 1.5, 2, 2, 1.5}, rasp = {-3.5, -4.5, -4.5, -3.5, -3.5, -6, -8, -9},
      level = {9.5, 8, 8.5, 10, 10, 9.5, 10, 10.5}},
  }
}

local files = { -- of the voices that don't go with an engine's own sound, in art/sound/blends/
  rally4 = "i4p_01600cc_motorsport_01", endurance4 = "i4p_02000cc_endurance_01", rally5 = "i5pt_1983_02000cc_motorsport_01",
  boxer4 = "b4p_1995_02000cc_modified_01", boxer4Big = "b4p_2008_02500cc_modified_01", race8 = "v8p_cp_2019_05000cc_gt_01",
  flatPlane8 = "V8_flat"
}

-- The voice for each of the game's sounds, by its name in small letters without "_exhaust". With a
-- limit the first voice is for engines with less torque than that (Nm, without boost).
-- Not here: sounds that already play an open recording at their most open (old flatheads, some
-- diesels), the other diesels, whose recordings are of another kind of engine, and sounds of other mods.
local fourCylinder = {small = "rally4", limit = 165, big = "endurance4"}
local bySound = {
  i4_2 = fourCylinder, i4_4 = fourCylinder, i4_3 = {big = "endurance4"},
  i4p_2000_02000cc_modified_01 = fourCylinder, -- recorded behind a silencer
  b4_2 = {small = "airCooled4", limit = 140, big = "boxer4"}, b4_3 = {big = "boxer4Big"}, b6 = {big = "boxer6"},
  i3 = {big = "threeA"}, i3_2 = {big = "threeB"}, i3_3 = {big = "threeC"}, i5 = {big = "rally5"}, i6_2 = {big = "inline6"},
  v6_2 = {big = "v6"}, v8_cross = {big = "race8"}, v8_cross_02 = {big = "race8"},
  v8_flat = {big = "flatPlane8"}, v8_flat_2 = {big = "flatPlane8"}, v10_2 = {big = "v10"}, v12 = {big = "v12"}
}
for number = 1, 3 do -- each of these holds the same recording three times
  bySound["i4p_01600cc_motorsport_0" .. number] = {big = "rally4"}
  bySound["i4p_02000cc_endurance_0" .. number] = {big = "endurance4"}
end
for _, name in ipairs({"rally5", "boxer4", "boxer4Big", "race8"}) do bySound[files[name]] = {big = name} end

-- blendFile: of the car's own exhaust sound. torque: the engine's highest without boost, Nm.
-- Returns the voice and the file it is in, or nil if there is none for this sound.
function M.find(blendFile, torque)
  local folder, sound = tostring(blendFile):match("^(.-)([^/]+)%.sfxBlend2D%.json$")
  if not sound or folder:lower():match("^/?(.*)$") ~= "art/sound/blends/" then return nil end
  local choice = bySound[(sound:lower():gsub("_exhaust$", ""))]
  if not choice then return nil end
  local name = choice.small and torque < choice.limit and choice.small or choice.big
  local voice = voices[name]
  voice.isRecording = voice.pulling.low == nil
  voice.muffling = voice.isRecording and openRecording or 0
  return voice, files[name] and string.format("art/sound/blends/%s_exhaust.sfxBlend2D.json", files[name]) or blendFile
end

return M
