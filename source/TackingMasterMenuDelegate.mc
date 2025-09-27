// TackingMasterMenuDelegate.mc
// Handles legacy/fallback Menu2 and the Settings submenu (Menu2 of toggles).
// Notes:
//  - Tap selects, Back pops.
//  - ToggleMenuItem flips state BEFORE onSelect() is invoked (per API spec).

using Toybox.WatchUi;
using Toybox.System;
using Toybox.Position as Position;
using Toybox.Math as Math;
using Toybox.Application as Application;
using Toybox.Lang as Lang;

// ---------------------------------------------
// Float-safe angle normalization (no '%' op)
// ---------------------------------------------
function normalizeAngle_f32(deg as Lang.Float) as Lang.Float {
    var turns = Math.floor(deg / 360.0);
    var a = deg - (turns * 360.0);
    if (a < 0.0) { a += 360.0; }
    return a;
}

// ---------------------------------------------
// Helper: current COG in degrees (0..360)
// ---------------------------------------------
function getCOG() as Lang.Float {
    var info = Position.getInfo();
    if (info != null && info.heading != null) {
        return (info.heading) / Math.PI * 180.0;
    }
    return 0.0;
}

// =======================================================
// Menu2 delegate for the first-level menu (Port/Starb/Settings)
// =======================================================
class TackingMasterMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        var id = item.getId();

        if (id.equals("idSetPortWD")) {
            // Set WindDirection to COG - 45°
            var cog = getCOG();
            var wd  = normalizeAngle_f32(cog - 45.0);
            Application.Storage.setValue("WindDirection", wd);
            WatchUi.requestUpdate();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;

        } else if (id.equals("idSetStarbWD")) {
            // Set WindDirection to COG + 45°
            var cog2 = getCOG();
            var wd2  = normalizeAngle_f32(cog2 + 45.0);
            Application.Storage.setValue("WindDirection", wd2);
            WatchUi.requestUpdate();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;

        } else if (id.equals("idSettings")) {
            // Build Settings submenu (Menu2 with toggle items)
            var settingsMenu = new WatchUi.Menu2({:title=>WatchUi.loadResource(Rez.Strings.menu_label_Settings), :focus=>0});

            // Optional footer hint (API 5.1+; guard with try/catch)
            try {
                settingsMenu.setFooter("Tap to toggle • BACK to close");
            } catch(e) { /* ignore on older devices */ }

            // Resources
            var strDrawBoat       = WatchUi.loadResource(Rez.Strings.menu_label_DrawBoat);
            var strShow           = WatchUi.loadResource(Rez.Strings.menu_label_Show);
            var strHide           = WatchUi.loadResource(Rez.Strings.menu_label_Hide);
            var strDrawNWSE       = WatchUi.loadResource(Rez.Strings.menu_label_DrawNWSE);
            var strDrawSpeedPlot  = WatchUi.loadResource(Rez.Strings.menu_label_DrawSpeedPlot);
            var strDrawPolarCog   = WatchUi.loadResource(Rez.Strings.menu_label_DrawPolarCogPlot);

            // Load current toggles (Null → true except explicit false)
            var bDrawBoat         = (Application.Storage.getValue("DrawBoat")         != false);
            var bDrawNWSE         = (Application.Storage.getValue("DrawNWSE")         != false);
            var bDrawSpeedPlot    = (Application.Storage.getValue("DrawSpeedPlot")    != false);
            var bDrawPolarCogPlot = (Application.Storage.getValue("DrawPolarCogPlot") != false);

            // Build toggle items
            settingsMenu.addItem(new WatchUi.ToggleMenuItem(
                strDrawBoat, {:enabled=>strShow, :disabled=>strHide}, "idDrawBoat", bDrawBoat,
                {:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));

            settingsMenu.addItem(new WatchUi.ToggleMenuItem(
                strDrawNWSE, {:enabled=>strShow, :disabled=>strHide}, "idDrawNWSE", bDrawNWSE,
                {:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));

            settingsMenu.addItem(new WatchUi.ToggleMenuItem(
                strDrawSpeedPlot, {:enabled=>strShow, :disabled=>strHide}, "idDrawSpeedPlot", bDrawSpeedPlot,
                {:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));

            settingsMenu.addItem(new WatchUi.ToggleMenuItem(
                strDrawPolarCog, {:enabled=>strShow, :disabled=>strHide}, "idDrawPolarCogPlot", bDrawPolarCogPlot,
                {:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));

            // Push submenu (its delegate defined below)
            WatchUi.pushView(settingsMenu, new Menu2SampleSubMenuDelegate(), WatchUi.SLIDE_UP);
            return;
        }
    }

    function onBack() {
        // Close this Menu2 and return to previous view
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// ===================================================================
// Settings submenu delegate (toggle persistence)
// ===================================================================
class Menu2SampleSubMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        // ToggleMenuItem flips state BEFORE this callback.
        var id = item.getId();
        var toggle = item as WatchUi.ToggleMenuItem;
        if (toggle == null) { return; }

        if (id.equals("idDrawBoat")) {
            Application.Storage.setValue("DrawBoat", toggle.isEnabled());
        } else if (id.equals("idDrawNWSE")) {
            Application.Storage.setValue("DrawNWSE", toggle.isEnabled());
        } else if (id.equals("idDrawSpeedPlot")) {
            Application.Storage.setValue("DrawSpeedPlot", toggle.isEnabled());
        } else if (id.equals("idDrawPolarCogPlot")) {
            Application.Storage.setValue("DrawPolarCogPlot", toggle.isEnabled());
        }

        WatchUi.requestUpdate();
    }

    function onBack() {
        // Pop only this submenu; parent menu remains beneath
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function onDone() {
        // Close submenu when done
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}
