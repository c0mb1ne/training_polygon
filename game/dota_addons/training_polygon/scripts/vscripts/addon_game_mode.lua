-- This is the entry-point to your game mode and should be used primarily to precache models/particles/sounds/etc

require('internal/util')
require('gamemode')

function Precache( context )

  PrecacheResource("soundfile", "soundevents/custom_sounds.vsndevts", context)
  PrecacheResource("soundfile", "soundevents/game_sounds_custom.vsndevts", context)
  PrecacheResource("particle", "particles/econ/events/ti8/msg_deny_ti8.vpcf", context)
  PrecacheResource("particle", "particles/newplayer_fx/last_hit_streak.vpcf", context)
  PrecacheResource("particle", "particles/ground_line.vpcf", context)
  PrecacheResource("particle", "particles/ui_mouseactions/bounding_area_view.vpcf", context)
  --[[ PrecacheResource("particle", "particles/ui_mouseactions/range_display.vpcf", context) ]]
  PrecacheResource("particle", "particles/ui_mouseactions/range_display.vpcf", context)
  PrecacheResource("particle", "particles/econ/events/ti4/blink_dagger_start_ti4.vpcf", context)
  PrecacheResource("particle", "particles/econ/events/ti4/blink_dagger_end_ti4.vpcf", context)
  PrecacheResource("particle", "particles/generic_gameplay/lasthit_coins.vpcf", context)
  PrecacheResource("particle", "particles/tp_custom_msg.vpcf", context)
  PrecacheResource("particle", "particles/tp_custom_msg_dot.vpcf", context)
  PrecacheResource("particle", "particles/tp_custom_msg_plus.vpcf", context)
  PrecacheResource("particle", "particles/tp_custom_msg_minus.vpcf", context)
  PrecacheResource("particle", "particles/tp_custom_msg_lucky.vpcf", context)
  PrecacheResource("particle", "particles/tp_custom_msg_unlucky.vpcf", context)
  PrecacheResource("particle", "particles/tp_custom_msg_miss.vpcf", context)
  PrecacheResource("particle", "particles/tp_custom_msg_good.vpcf", context)
  PrecacheResource("particle", "particles/msg_fx/msg_deniable_start.vpcf", context)
  PrecacheModel("models/items/kunkka/kunkka_immortal/kunkka_shark_fin.vmdl", context)
  PrecacheModel("models/items/kunkka/kunkka_immortal/kunkka_shark_immortal.vmdl", context)
  PrecacheModel("models/items/kunkka/kunkka_immortal/kunkka_shark_immortal_splash_a.vmdl", context)

end

-- Create the game mode when we activate
function Activate()
  GameRules.GameMode = GameMode()
  GameRules.GameMode:_InitGameMode()
end

