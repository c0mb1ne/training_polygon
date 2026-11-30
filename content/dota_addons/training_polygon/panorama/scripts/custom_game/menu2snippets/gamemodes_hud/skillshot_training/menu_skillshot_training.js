$.Msg('skillshot_training menu hud loaded');

var skillshotSelectedSpell = 'mirana_arrow';
var skillshotSpellButtons = {};

function skillshotSpellDisplayName(spellName) {
    var localized = $.Localize('#DOTA_Tooltip_ability_' + spellName);
    return localized || spellName;
}

function skillshotDrawSpells(data) {
    var container = $('#skillshotSpellList');
    container.RemoveAndDeleteChildren();
    skillshotSpellButtons = {};

    var spellNames = [];
    for (var spellName in data.data) {
        spellNames.push(spellName);
    }
    spellNames.sort(function(a, b) {
        var nameA = skillshotSpellDisplayName(a);
        var nameB = skillshotSpellDisplayName(b);
        return nameA > nameB ? 1 : (nameA < nameB ? -1 : 0);
    });

    for (var i = 0; i < spellNames.length; i++) {
        (function(spellName) {
            var button = $.CreatePanel('RadioButton', container, 'skillshot_spell_' + spellName);
            button.AddClass('SkillshotSpellButton');
            button.SetAttributeString('group', 'skillshotSpellChoice');
            button.checked = spellName === skillshotSelectedSpell;

            var image = $.CreatePanel('DOTAAbilityImage', button, 'skillshot_spell_image_' + spellName);
            image.abilityname = spellName;
            image.AddClass('SkillshotSpellImage');
            image.SetPanelEvent('onmouseover', function() {
                $.DispatchEvent('DOTAShowAbilityTooltip', image, spellName);
            });
            image.SetPanelEvent('onmouseout', function() {
                $.DispatchEvent('DOTAHideAbilityTooltip', image);
            });

            button.SetPanelEvent('onactivate', function() {
                skillshotSelectedSpell = spellName;
            });
            skillshotSpellButtons[spellName] = button;
        })(spellNames[i]);
    }
}

function startGame() {
    if (!skillshotSelectedSpell) {
        $('#errorMsg').text = $.Localize('#skillshotChooseSpell');
        return;
    }
    GameEvents.SendCustomGameEventToServer('activate_game_mode', {
        gameModeName: 'skillshot_training',
        spellName: skillshotSelectedSpell
    });
}

CreateSoundSettings($('#soundSettingsContainer'), {
    scope: 'skillshot_training',
    onChange: function(type, soundId, scope) {}
});

GameEvents.Subscribe('skillshot_training_spell_table', skillshotDrawSpells);
GameEvents.SendCustomGameEventToServer('get_skillshot_training_spell_table', {});
