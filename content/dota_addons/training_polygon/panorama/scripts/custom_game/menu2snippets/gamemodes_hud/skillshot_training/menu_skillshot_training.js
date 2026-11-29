$.Msg('skillshot_training menu hud loaded')
GameEvents.SendCustomGameEventToServer (
	"get_skillshot_training_spell_table",
	{
	}
);

function startGame() {
	var errorMsg=$('#errorMsg')

	// TODO: gather any mode-specific toggle/setting values here, like dodge.js's
	// yashaKaya/hardcoreMode or timing.js's rubickMode/helperMode/abilityLevel

    GameEvents.SendCustomGameEventToServer("activate_game_mode",
		{
			gameModeName: "skillshot_training",
	 	});
}

function saveData(data){
    $.Msg(JSON.stringify(data));
}
var soundSettings = CreateSoundSettings($('#soundSettingsContainer'), {
    scope: 'skillshot_training',
    onChange: function(type, soundId, scope) {
        // Optional callback
    }
});

GameEvents.Subscribe("skillshot_training_spell_table", saveData);
