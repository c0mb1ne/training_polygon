$.Msg('invoker_procast gameplay hud loaded')

var procastNames = {
    invoker_tornado: 'Tornado',
    invoker_emp: 'EMP',
    invoker_sun_strike: 'Sun Strike',
    invoker_chaos_meteor: 'Meteor',
    invoker_deafening_blast: 'Blast',
    item_cyclone: 'Eul'
};

function procastName(name) {
    var token = '#DOTA_Tooltip_Ability_' + name;
    var localized = $.Localize(token);
    return localized === token ? (procastNames[name] || name) : localized;
}

function signedSeconds(value) {
    return (value >= 0 ? '+' : '') + Number(value).toFixed(3) + 's';
}

function clearChildren(id) {
    $.Each($('#' + id).Children(), function(panel) {
        panel.DeleteAsync(0);
    });
}

function updateProcastState(data) {
    $('#ipComboName').text = data.comboLabel;
    $('#ipStatusResistance').text = data.statusResistance + '%';
    $('#ipQuas').text = data.quas;
    $('#ipWex').text = data.wex;
    $('#ipExort').text = data.exort;
}

function updateProcastStats(data) {
    $('#ipStats').text = $.Localize('#invoker_procast_attempts') + ': ' + data.attempts;
}

function addResultLabel(parent, text, className, good) {
    var label = $.CreatePanel('Label', parent, '');
    label.text = text;
    label.AddClass(className);
    if (good !== undefined) label.AddClass(good ? 'Good' : 'Bad');
    return label;
}

function showProcastResult(data) {
    var report = $('#ipResults');
    report.style.visibility = 'visible';
    report.RemoveClass('Updated');
    $.Schedule(0.01, function() { report.AddClass('Updated'); });

    clearChildren('ipStepResults');
    clearChildren('ipDamageResults');
    clearChildren('ipLandingResults');

    for (var key in data.steps) {
        var step = data.steps[key];
        var stepGood = step.castGood && step.impactGood;
        var row = $.CreatePanel('Panel', $('#ipStepResults'), '');
        row.AddClass('IPStepResult');
        row.AddClass(stepGood ? 'Good' : 'Bad');

        var icon = $.CreatePanel('DOTAAbilityImage', row, '');
        icon.abilityname = step.name;
        icon.AddClass('IPResultIcon');
        addResultLabel(row, procastName(step.name), 'IPResultName', stepGood);
        addResultLabel(row, $.Localize('#invoker_procast_cast') + ' ' +
            (step.cast ? signedSeconds(step.castDelta) : $.Localize('#invoker_procast_missing')),
            'IPResultValue', step.castGood);
        addResultLabel(row, $.Localize('#invoker_procast_impact') + ' ' +
            (step.hit ? signedSeconds(step.impactDelta) : $.Localize('#invoker_procast_missed')),
            'IPResultValue', step.impactGood);
    }

    addResultLabel($('#ipDamageResults'), $.Localize('#invoker_procast_total_damage') + ': ' + data.totalDamage, 'IPDamageLabel');
    addResultLabel($('#ipDamageResults'), $.Localize('#invoker_procast_meteor_damage') + ': ' + data.meteorDamage +
        ' · ' + $.Localize('#invoker_procast_burn_applications') + ': ' + data.burnCount, 'IPDamageLabel');

    if (data.landingGaps && Object.keys(data.landingGaps).length > 0) {
        addResultLabel($('#ipLandingResults'), $.Localize('#invoker_procast_landing_gaps'), 'IPDamageLabel');
        for (var gapKey in data.landingGaps) {
            var gap = data.landingGaps[gapKey];
            var text = procastName(gap.name) + ': ';
            text += gap.available ? signedSeconds(gap.gap) + ' (' + $.Localize('#invoker_procast_target_time') + ' ' + signedSeconds(gap.expected) + ')' : $.Localize('#invoker_procast_no_measurement');
            var gapGood = gap.available && Math.abs(gap.gap - gap.expected) <= data.tolerance;
            addResultLabel($('#ipLandingResults'), text, 'IPGapLabel', gapGood);
        }
    }
}

function changeProcastOrb(orb, delta) {
    GameEvents.SendCustomGameEventToServer('invoker_procast_set_orb', {orb: orb, delta: delta});
}

function levelAllProcastOrbs() {
    GameEvents.SendCustomGameEventToServer('invoker_procast_level_all_orbs', {});
}

function resetProcast() {
    GameEvents.SendCustomGameEventToServer('invoker_procast_reset', {});
}

function nextProcastCombo() {
    GameEvents.SendCustomGameEventToServer('invoker_procast_next_combo', {});
}

function changeProcastStatusResistance(delta) {
    GameEvents.SendCustomGameEventToServer('invoker_procast_set_status_resistance', {delta: delta});
}

function hideProcastSettings() {
    $('#ipControls').style.visibility = 'collapse';
    $('#ipShowSettings').style.visibility = 'visible';
}

function showProcastSettings() {
    $('#ipShowSettings').style.visibility = 'collapse';
    $('#ipControls').style.visibility = 'visible';
}

function stopTraining() {
    GameEvents.SendCustomGameEventToServer('invoker_procast_training_end', {});
}

GameEvents.Subscribe('invoker_procast_state', updateProcastState);
GameEvents.Subscribe('invoker_procast_stats', updateProcastStats);
GameEvents.Subscribe('invoker_procast_result', showProcastResult);
GameEvents.SendCustomGameEventToServer('get_invoker_procast_state', {});
