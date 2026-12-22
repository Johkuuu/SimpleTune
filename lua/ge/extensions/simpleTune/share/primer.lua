-- SimpleTune: a made-up build with the words most builds are made of. Only data.
-- textCodec.lua reads it before every build code, so that a code only has to carry what is
-- special about a build. That makes a code about a third shorter.
--
-- FROZEN: every character counts. Any change breaks all codes already shared and needs a
-- new code version (see buildCode.lua).

return table.concat({
  [["_engine_ecu_sport","_engine_internals_heavy","_turbo_i6_petrol_stage2","_supercharger_v8_stage3","_i4_diesel",]],
  [["_transmission_8A_race","_converter_race","_flywheel_race","_transaxle_7DCT","_transfer_case_AWD_race",]],
  [["_strut_F_race","_spring_F_race","_shock_R_sport","_swaybar_R_race","_axle_R","_leaf_R_heavy","_brake_F_carbon",]],
  [["_differential_R_LSD","_differential_R_welded","_differential_F_locking","_finaldrive_R_race",]],
  [["_undertray","_diffuser_R","_wing_race","_seats_R","_sparetire","n2o_shot_100","n2o_bottle_10lb",]],
  [["wheel_01a_17x8_F","tire_F_225_45_17_sport","tire_R_255_40_17_race","tire_F_245_40_18_drift","brakepad_F_race",]],
  [[{"build":{"alignment":{"$camber_FR":0.975,"$camber_RR":0.985,"$caster_FR":1.02,"$toe_FR":0.999,"$toe_RR":1.001},]],
  [["body":{"balance":0.02,"downforceFront":100,"downforceRear":150,"drag":0.8,"weight":0.85},]],
  [["carParts":{"/_ABS/":"_ABS","/_body/_rollcage/":"","/_body/_seat_FR/":"_seat_FR","/_body/_seats_R/":"_seats_R",]],
  [["/_body/_spoiler/":"_spoiler_sport","/_bumper_F/_lip_F/":"_lip_F_sport","/_bumper_F/_splitter_F/":"",]],
  [["/_chassis/_sideskirt_L/":"_sideskirt_L","/_chassis/_sideskirt_R/":"_sideskirt_R",]],
  [["/_engine/":"_engine_v8_5.0","/_engine/_engine_v8_ecu/":"_engine_v8_ecu_race",]],
  [["/_engine/_engine_v8_internals/":"_engine_v8_internals_ultra","/_engine/_exhaust_v8/":"_exhaust_v8_race",]],
  [["/_engine/_intake_v8/":"_intake_v8_turbo_stage3","/_engine/_oilpan_v8/":"_oilpan_v8_race","/_engine/n2o_system/":"",]],
  [["/_engine/_transmission/":"_transmission_6M_race","/_engine/_transmission/_flywheel/":"_flywheel_light",]],
  [["/_engine/_transmission/_transfer_case/":"_transfer_case_RWD","/_radiator/":"_radiator_race",]],
  [["/_suspension_F/_coilover_F/":"_coilover_F_race","/_suspension_F/_differential_F/":"_differential_F_race",]],
  [["/_suspension_F/_differential_F/_finaldrive_F/":"_finaldrive_F_race",]],
  [["/_suspension_F/_hub_F/":"_hub_F_5","/_suspension_F/_hub_F/_brake_F/":"_brake_F_race",]],
  [["/_suspension_F/_hub_F/_brake_F/brakepad_F/":"brakepad_F_sport","/_suspension_F/_hub_F/wheel_F_5/":"wheel_02a_18x9_F",]],
  [["/_suspension_F/_hub_F/wheel_F_5/tire_F_18x9/":"tire_F_245_40_18_sport","/_suspension_F/_steering/":"_steering_race",]],
  [["/_suspension_F/_steering/_power_steering/":"_power_steering","/_suspension_F/_swaybar_F/":"_swaybar_F_race",]],
  [["/_suspension_R/_coilover_R/":"_coilover_R_race","/_suspension_R/_differential_R/":"_differential_R_race",]],
  [["/_suspension_R/_differential_R/_finaldrive_R/":"_finaldrive_R_race",]],
  [["/_suspension_R/_hub_R/":"_hub_R_5","/_suspension_R/_hub_R/_brake_R/":"_brake_R_race",]],
  [["/_suspension_R/_hub_R/_brake_R/brakepad_R/":"brakepad_R_sport","/_suspension_R/_hub_R/wheel_R_5/":"wheel_02a_18x9_R",]],
  [["/_suspension_R/_hub_R/wheel_R_5/tire_R_18x9/":"tire_R_265_35_18_sport","/_suspension_R/_swaybar_R/":"_swaybar_R_race"},]],
  [["chassis":{"antiRollFront":1.2,"antiRollRear":1.3,"brakeBias":0.6,"brakeForce":1.2,"dampingFront":1.25,"dampingRear":1.25,]],
  [["handbrake":2,"heightFront":-0.03,"heightRear":-0.03,"stiffnessFront":1.5,"stiffnessRear":1.5},]],
  [["engine":{"folder":"","name":"6.2L V8 Engine","part":"_engine_v8_6.2","parts":{"/_engine_v8_ecu/":"_engine_v8_ecu_race",]],
  [["/_engine_v8_internals/":"_engine_v8_internals_race","/_exhaust_v8/":"_exhaust_v8_race",]],
  [["/_intake_v8/":"_intake_v8_supercharger_stage2","/_oilpan_v8/":"_oilpan_v8_race"}},"isElectric":true,]],
  [["kits":{"supercharger":{"folder":"","name":" - Stage 3 (v8)","part":"_supercharger_v8_stage3"},]],
  [["turbocharger":{"folder":"","name":" - Stage 3 Turbocharger (i6 petrol)","part":"_turbo_i6_petrol_stage3"}},"model":"",]],
  [["ownEngine":{"folder":"","mod":"","name":"2.0L I4 Turbo Engine","part":"_engine_i4_2.0","parts":{"/_engine_i4_ecu/":"_engine_i4_ecu_race",]],
  [["/_engine_i4_internals/":"_engine_i4_internals_ultra","/_exhaust_i4/":"_exhaust_i4_race",]],
  [["/_intake_i4/":"_turbo_i4_stage3","/_oilpan_i4/":"_oilpan_i4_race"}},]],
  [["tires":{"gripFront":1.2,"gripRear":1.2,"pressureFront":28,"pressureRear":28},"vehicleName":"ETK 800-Series"},]],
  [["engine":"5.0L V10 Engine","name":"Drift build","settings":{"exhaust":"straight","gearing":1.1,"indestructible":true,]],
  [["power":1.5,"rearPower":0.6,"regen":1,"revDrop":200,"revLimit":8000,"superchargerPSI":15,"turboPSI":25}}]]
})
