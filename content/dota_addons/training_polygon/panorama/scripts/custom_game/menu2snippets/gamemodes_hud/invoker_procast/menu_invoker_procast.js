$.Msg('invoker_procast menu hud loaded')

var procastCombos = [];
var selectedProcastCombo = 'tornado_emp';

function clearProcastCombos() {
    $.Each($('#comboList').Children(), function(panel) {
        panel.DeleteAsync(0);
    });
}

function drawProcastCombos() {
    clearProcastCombos();
    var parent = $('#comboList');

    for (var key in procastCombos) {
        (function(combo) {
            var row = $.CreatePanel('RadioButton', parent, 'procast_' + combo.id);
            row.AddClass('IPComboChoice');
            row.SetAttributeString('group', 'invokerProcastCombos');
            row.checked = combo.id === selectedProcastCombo;
            row.SetPanelEvent('onactivate', function() {
                selectedProcastCombo = combo.id;
            });

            for (var abilityKey in combo.abilities) {
                var icon = $.CreatePanel('DOTAAbilityImage', row, 'icon_' + abilityKey);
                icon.abilityname = combo.abilities[abilityKey];
                icon.AddClass('IPComboAbility');
            }
            var label = $.CreatePanel('Label', row, 'comboLabel');
            label.AddClass('IPComboLabel');
            label.text = $.Localize(combo.label);
        })(procastCombos[key]);
    }
}

function receiveProcastCombos(data) {
    procastCombos = data.data || [];
    drawProcastCombos();
}

function startGame() {
    GameEvents.SendCustomGameEventToServer('activate_game_mode', {
        gameModeName: 'invoker_procast',
        combo: selectedProcastCombo
    });
}

var soundSettings = CreateSoundSettings($('#soundSettingsContainer'), {
    scope: 'invoker_procast'
});

GameEvents.Subscribe('invoker_procast_spell_table', receiveProcastCombos);
GameEvents.SendCustomGameEventToServer('get_invoker_procast_spell_table', {});
