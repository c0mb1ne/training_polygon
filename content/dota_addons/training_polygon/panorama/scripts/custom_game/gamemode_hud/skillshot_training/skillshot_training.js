$.Msg('skillshot_training gameplay hud loaded');

var skillshotHeroButtons = {};
var skillshotSelectedHeroIcons = {};
var skillshotHeroList = [];
var skillshotRequestedHeroes = {};
var skillshotEnabledHeroes = {};
var skillshotLoadingHeroes = {};
var skillshotSwitchersCreated = false;

function stopTraining() {
    GameEvents.SendCustomGameEventToServer('skillshot_training_training_end', {});
}

function skillshotCloseHeroPool() {
    var popup = $('#heroPoolPopup');
    if (popup) {
        popup.style.visibility = 'collapse';
    }
}

function skillshotOpenHeroPool() {
    var popup = $('#heroPoolPopup');
    if (!popup) return;
    popup.style.visibility = popup.style.visibility === 'visible' ? 'collapse' : 'visible';
}

function skillshotHideSettings() {
    skillshotCloseHeroPool();
    var showButton = $('#unHideSettings');
    showButton.style.visibility = 'visible';
    $('#additionalSettings').style.visibility = 'collapse';
    showButton.AddClass('attentionAnimation');
    $.Schedule(1.5, function() {
        if (showButton && showButton.IsValid()) {
            showButton.RemoveClass('attentionAnimation');
        }
    });
}

function skillshotShowSettings() {
    $('#unHideSettings').style.visibility = 'collapse';
    $('#additionalSettings').style.visibility = 'visible';
}

function skillshotCreateNumberSwitcher(containerId, id, min, max, step, value, eventName, x10, x100) {
    var container = $(containerId);
    container.RemoveAndDeleteChildren();
    var switcher = $.CreatePanel('Panel', container, id);
    switcher.SetAttributeString('min', String(min));
    switcher.SetAttributeString('max', String(max));
    switcher.SetAttributeString('step', String(step));
    switcher.SetAttributeString('placeholder', String(value));
    switcher.SetAttributeString('x10control', x10 ? '1' : '0');
    switcher.SetAttributeString('x100control', x100 ? '1' : '0');
    switcher.SetAttributeString('onClickEvent', eventName);
    switcher.BLoadLayout('file://{resources}/layout/custom_game/menu2snippets/number_switcher.xml', false, false);
}

function skillshotApplySettings(data) {
    if (!skillshotSwitchersCreated) {
        skillshotCreateNumberSwitcher('#botCountControl', 'skillshot_bot_count', 0, data.max_bots, 1,
            data.bot_count, 'skillshot_training_bot_count_change', false, false);
        skillshotCreateNumberSwitcher('#msControl', 'skillshot_move_speed', data.move_speed_min, data.move_speed_max, 1,
            data.move_speed, 'skillshot_training_ms_change', true, true);
        skillshotCreateNumberSwitcher('#reactionTimeControl', 'skillshot_reaction_time',
            data.reaction_time_min, data.reaction_time_max, 0.05,
            data.reaction_time, 'skillshot_training_reaction_time_change', false, false);
        skillshotCreateNumberSwitcher('#spawnMinControl', 'skillshot_spawn_min',
            data.distance_min, data.distance_max, 10,
            data.spawn_min, 'skillshot_training_spawn_min_change', true, true);
        skillshotCreateNumberSwitcher('#spawnMaxControl', 'skillshot_spawn_max',
            data.distance_min, data.distance_max, 10,
            data.spawn_max, 'skillshot_training_spawn_max_change', true, true);
        skillshotCreateNumberSwitcher('#despawnDistanceControl', 'skillshot_despawn_distance',
            data.distance_min, data.distance_max, 10,
            data.despawn_distance, 'skillshot_training_despawn_distance_change', true, true);
        skillshotSwitchersCreated = true;
    }
    $('#runStay').checked = data.run_mode === 'stay';
    $('#runBase').checked = data.run_mode === 'base';
    $('#runRandom').checked = data.run_mode === 'random';
    $('#dodgeToggle').checked = !!data.dodge_enabled;
    $('#destinationDespawnToggle').checked = !!data.despawn_on_destination;
    $('#distanceDespawnToggle').checked = !!data.despawn_on_max_distance;
    $('#yashaKayaToggle').checked = !!data.yasha_kaya;
    $('#aetherLensToggle').checked = !!data.aether_lens;
    $('#aoeNone').checked = data.aoe_item === 'none';
    $('#aoeShiva').checked = data.aoe_item === 'item_shivas_guard';
    $('#aoeChasm').checked = data.aoe_item === 'item_chasm_stone';
}

function skillshotHullLabel(hullName) {
    var labels = {
        DOTA_HULL_SIZE_SMALL: 'Small hull',
        DOTA_HULL_SIZE_REGULAR: 'Regular hull',
        DOTA_HULL_SIZE_SIEGE: 'Siege hull',
        DOTA_HULL_SIZE_HERO: 'Hero hull',
        DOTA_HULL_SIZE_HUGE: 'Huge hull'
    };
    return labels[hullName] || 'Other hull';
}

function skillshotHeroTooltip(panel, heroName) {
    var tooltip = heroName.replace('npc_dota_hero_', '').replace(/_/g, ' ');
    panel.SetPanelEvent('onmouseover', function() {
        $.DispatchEvent('DOTAShowTextTooltip', panel, tooltip);
    });
    panel.SetPanelEvent('onmouseout', function() {
        $.DispatchEvent('DOTAHideTextTooltip', panel);
    });
}

function skillshotRenderSelectedHeroes() {
    var container = $('#heroPoolSelectedIcons');
    if (!container) return;
    container.RemoveAndDeleteChildren();
    skillshotSelectedHeroIcons = {};
    var selectedCount = 0;

    for (var i = 0; i < skillshotHeroList.length; i++) {
        var heroName = skillshotHeroList[i].hero_name;
        if (!skillshotRequestedHeroes[heroName]) continue;
        selectedCount++;

        (function(name, index) {
            var panel = $.CreatePanel('Panel', container, 'skillshot_selected_hero_' + index);
            panel.AddClass('SkillshotSelectedHero');
            var image = $.CreatePanel('DOTAHeroImage', panel, 'skillshot_selected_icon_' + index);
            image.heroimagestyle = 'icon';
            image.heroname = name;
            image.AddClass('SkillshotHeroImage');
            var loading = $.CreatePanel('Panel', panel, 'skillshot_selected_loading_' + index);
            loading.AddClass('SkillshotHeroLoadingIcon');
            skillshotHeroTooltip(panel, name);
            skillshotSelectedHeroIcons[name] = panel;
        })(heroName, i);
    }

    if (selectedCount === 0) {
        var empty = $.CreatePanel('Label', container, 'skillshotPoolEmpty');
        empty.AddClass('SkillshotPoolEmpty');
        empty.text = $.Localize('#skillshotPoolEmpty');
    }
}

function skillshotBuildHeroPool(data) {
    var heroes = [];
    for (var key in data.hero_list) {
        heroes.push(data.hero_list[key]);
    }
    heroes.sort(function(a, b) {
        if (a.hull_size !== b.hull_size) return a.hull_size - b.hull_size;
        if (a.turn_rate !== b.turn_rate) return a.turn_rate - b.turn_rate;
        return a.hero_name > b.hero_name ? 1 : (a.hero_name < b.hero_name ? -1 : 0);
    });
    skillshotHeroList = heroes;

    var container = $('#heroPoolList');
    container.RemoveAndDeleteChildren();
    skillshotHeroButtons = {};
    var currentGroup = '';
    var grid = null;

    for (var i = 0; i < heroes.length; i++) {
        var hero = heroes[i];
        var group = String(hero.hull_size) + '_' + String(hero.turn_rate);
        if (group !== currentGroup) {
            currentGroup = group;
            var header = $.CreatePanel('Label', container, 'skillshot_pool_header_' + group);
            header.AddClass('SkillshotPoolGroupHeader');
            header.text = skillshotHullLabel(hero.hull_name) + ' (' + hero.hull_size + ')' +
                ' · turn rate ' + Number(hero.turn_rate).toFixed(2);
            grid = $.CreatePanel('Panel', container, 'skillshot_pool_grid_' + group);
            grid.AddClass('SkillshotPoolGroup');
        }

        (function(heroName, index) {
            var button = $.CreatePanel('RadioButton', grid, 'skillshot_pool_hero_' + index);
            button.AddClass('SkillshotHeroButton');
            button.SetAttributeString('group', 'skillshot_pool_choice_' + index);
            button.checked = !!skillshotRequestedHeroes[heroName];

            var image = $.CreatePanel('DOTAHeroImage', button, 'skillshot_pool_icon_' + index);
            image.heroimagestyle = 'icon';
            image.heroname = heroName;
            image.AddClass('SkillshotHeroImage');
            var loading = $.CreatePanel('Panel', button, 'skillshot_pool_loading_' + index);
            loading.AddClass('SkillshotHeroLoadingIcon');
            skillshotHeroTooltip(button, heroName);

            button.SetPanelEvent('onactivate', function() {
                var requested = !skillshotRequestedHeroes[heroName];
                skillshotRequestedHeroes[heroName] = requested;
                button.checked = requested;
                skillshotRenderSelectedHeroes();
                GameEvents.SendCustomGameEventToServer('skillshot_training_hero_pool_toggle', {
                    hero_name: heroName,
                    value: requested ? 1 : 0
                });
            });
            skillshotHeroButtons[heroName] = button;
        })(hero.hero_name, i);
    }
    skillshotRenderSelectedHeroes();
    skillshotUpdatePoolState();
}

function skillshotUpdatePoolState() {
    for (var heroName in skillshotHeroButtons) {
        var button = skillshotHeroButtons[heroName];
        var requested = !!skillshotRequestedHeroes[heroName];
        var enabled = !!skillshotEnabledHeroes[heroName];
        var loading = !!skillshotLoadingHeroes[heroName];
        button.checked = requested;
        button.SetHasClass('SkillshotHeroEnabled', enabled);
        button.SetHasClass('SkillshotHeroDisabled', !requested);
        button.SetHasClass('SkillshotHeroLoading', loading);
    }
    for (var selectedName in skillshotSelectedHeroIcons) {
        var icon = skillshotSelectedHeroIcons[selectedName];
        icon.SetHasClass('SkillshotHeroEnabled', !!skillshotEnabledHeroes[selectedName]);
        icon.SetHasClass('SkillshotHeroLoading', !!skillshotLoadingHeroes[selectedName]);
    }
}

function skillshotReceivePoolState(data) {
    skillshotRequestedHeroes = data.requested || {};
    skillshotEnabledHeroes = data.enabled || {};
    skillshotLoadingHeroes = data.loading || {};
    skillshotRenderSelectedHeroes();
    skillshotUpdatePoolState();
}

function skillshotSendToggle(id, eventName) {
    $(id).SetPanelEvent('onactivate', function() {
        GameEvents.SendCustomGameEventToServer(eventName, {value: $(id).checked ? 1 : 0});
    });
}

function skillshotSelectAoeItem(value) {
    GameEvents.SendCustomGameEventToServer('skillshot_training_aoe_item_change', {value: value});
}

function skillshotSelectRunMode(value) {
    GameEvents.SendCustomGameEventToServer('skillshot_training_run_mode_change', {value: value});
}

function skillshotSwitchTeams() {
    GameEvents.SendCustomGameEventToServer('skillshot_training_switch_teams', {});
}

skillshotSendToggle('#dodgeToggle', 'skillshot_training_dodge_toggle');
skillshotSendToggle('#destinationDespawnToggle', 'skillshot_training_destination_despawn_toggle');
skillshotSendToggle('#distanceDespawnToggle', 'skillshot_training_distance_despawn_toggle');
skillshotSendToggle('#yashaKayaToggle', 'skillshot_training_yasha_kaya_toggle');
skillshotSendToggle('#aetherLensToggle', 'skillshot_training_aether_lens_toggle');
$('#runStay').SetPanelEvent('onactivate', function() { skillshotSelectRunMode('stay'); });
$('#runBase').SetPanelEvent('onactivate', function() { skillshotSelectRunMode('base'); });
$('#runRandom').SetPanelEvent('onactivate', function() { skillshotSelectRunMode('random'); });
$('#aoeNone').SetPanelEvent('onactivate', function() { skillshotSelectAoeItem('none'); });
$('#aoeShiva').SetPanelEvent('onactivate', function() { skillshotSelectAoeItem('item_shivas_guard'); });
$('#aoeChasm').SetPanelEvent('onactivate', function() { skillshotSelectAoeItem('item_chasm_stone'); });
$('#unHideSettings').style.visibility = 'collapse';
skillshotCloseHeroPool();

GameEvents.Subscribe('skillshot_training_settings', skillshotApplySettings);
GameEvents.Subscribe('skillshot_training_hero_pool_state', skillshotReceivePoolState);
GameEvents.Subscribe('dotadb_get_hero_list_by_hull_answer', skillshotBuildHeroPool);
GameEvents.SendCustomGameEventToServer('dotadb_get_hero_list_by_hull', {});
GameEvents.SendCustomGameEventToServer('skillshot_training_hud_ready', {});
