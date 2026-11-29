$.Msg('skillshot_training gameplay hud loaded')
function stopTraining(){
    GameEvents.SendCustomGameEventToServer("skillshot_training_training_end", {});
}