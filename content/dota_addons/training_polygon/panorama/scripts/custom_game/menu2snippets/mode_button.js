var mode = $.GetContextPanel().GetAttributeString("mode", "")

var menuContent = $.GetContextPanel().GetParent().GetParent().GetParent().GetParent().GetParent();
var leftMenu = $.GetContextPanel().GetParent().GetParent().GetParent().GetParent().GetParent().GetParent().GetParent().GetParent().GetParent().FindChild("menu_left_bar");
var playButton = leftMenu.FindChild("menu_button_container").FindChild("menu_play")

var modeName = $('#mode_name')
modeName.text = $.Localize('#' + mode)

var videoPanel = $('#mode_video')
var poster = $('#mode_poster')
var hovered = false

videoPanel.SetMovie('file://{resources}/videos/' + mode + '.webm')
poster.SetImage('file://{images}/custom_game/posters/' + mode + '.png')

$.GetContextPanel().SetPanelEvent("onactivate", function() {
    $.Msg('clicked')
    GameEvents.SendCustomGameEventToServer("main_menu_load_page_request", {
        page: "file://{resources}/layout/custom_game/menu2snippets/gamemodes_hud/" + mode + "/menu_" + mode + ".xml"
    });
})

$.GetContextPanel().SetPanelEvent("onmouseover", function() {
    hovered = true
    videoPanel.Play()
    // give the video a moment to produce a frame before hiding the poster
    $.Schedule(0.1, function() {
        if (hovered) poster.AddClass('hidden')
    })
})

$.GetContextPanel().SetPanelEvent("onmouseout", function() {
    hovered = false
    videoPanel.Pause()
})

function clearMenuContentAndDrawModePanel() {
    playButton.checked = false
    $.Each(menuContent.Children(), function(oPanel) {
        oPanel.DeleteAsync(0)
    });
}