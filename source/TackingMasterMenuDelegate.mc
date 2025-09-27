// ============================================================================
// TackingMasterMenuDelegate.mc  (bata.2)
// ----------------------------------------------------------------------------
// Purpose : Handle legacy/fallback Menu2 flows, including the Settings
//           submenu of toggles. Also provides helpers to set WindDirection
//           to COG±45° when Action Menu is unavailable.
// Notes   :
//   - ToggleMenuItem flips state BEFORE onSelect() (API behavior).
//   - ID comparisons use null guards + .equals().
//   - Angle normalization uses normalize360i() from TackingMasterMath.mc.
// ============================================================================

using Toybox.WatchUi;
using Toybox.System;
using Toybox.Position as Position;
using Toybox.Math as Math;
using Toybox.Application as Application;
using Toybox.Lang as Lang;

// ---------------------------------------------------------------------------
// Helper: Current COG in degrees [0..360)
// Precond.: Position.getInfo() may be null; heading is radians when present.
// Side fx : None.
// ---------------------------------------------------------------------------
function getCOG() as Lang.Float {
    var info = Position.getInfo();
    if (info != null && info.heading != null) {
        return (info.heading) / Math.PI * 180.0; // radians → degrees
    }
    return 0.0;
}

// ============================================================================
// First-level Menu2 delegate (Port/Starb/Settings)
// ============================================================================
class TackingMasterMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    // Purpose : Handle selections on the legacy top-level menu.
    function onSelect(item) {
        var id = item.getId();
        if (id == null) { return; } // defensive

        if (id.equals("idSetPortWD")) {
            // Set WindDirection = COG - 45°  (persist as Long [0..359])
            var cog = getCOG();
            var wd  = normalize360i(cog - 45.0);
            Application.Storage.setValue("WindDirection", wd);
            WatchUi.requestUpdate();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;

        } else if (id.equals("idSetStarbWD")) {
            // Set WindDirection = COG + 45°  (persist as Long [0..359])
            var cog2 = getCOG();
            var wd2  = normalize360i(cog2 + 45.0);
            Application.Storage.setValue("WindDirection", wd2);
            WatchUi.requestUpdate();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;

        } else if (id.equals("idSettings")) {
            // Build Settings submenu (Menu2 with toggles)
            var settingsMenu = new WatchUi.Menu2({
                :title => WatchUi.loadResource(Rez.Strings.menu_label_Settings),
                :focus => 0
            });

            // Optional footer hint (guard for older runtimes)
            try { settingsMenu.setFooter("Tap to toggle • BACK to close"); } catch(e) {}

            // Resources
            var strDrawBoat       = WatchUi.loadResource(Rez.Strings.menu_label_DrawBoat);
            var strShow           = WatchUi.loadResource(Rez.Strings.menu_label_Show);
            var strHide           = WatchUi.loadResource(Rez.Strings.menu_label_Hide);
            var strDrawNWSE       = WatchUi.loadResource(Rez.Strings.menu_label_DrawNWSE);
            var strDrawSpeedPlot  = WatchUi.loadResource(Rez.Strings.menu_label_DrawSpeedPlot);
            var strDrawPolarCog   = WatchUi.loadResource(Rez.Strings.menu_label_DrawPolarCogPlot);

            // read-with-default then persist (do not leave Nulls)
            var v;

            v = Application.Storage.getValue("DrawBoat");
            if (v == null) { v = true;  Application.Storage.setValue("DrawBoat", v); }
            var bDrawBoat = (v != false);

            v = Application.Storage.getValue("DrawNWSE");
            if (v == null) { v = false; Application.Storage.setValue("DrawNWSE", v); }
            var bDrawNWSE = (v != false);

            v = Application.Storage.getValue("DrawSpeedPlot");
            if (v == null) { v = true;  Application.Storage.setValue("DrawSpeedPlot", v); }
            var bDrawSpeedPlot = (v != false);

            v = Application.Storage.getValue("DrawPolarCogPlot");
            if (v == null) { v = false; Application.Storage.setValue("DrawPolarCogPlot", v); }
            var bDrawPolarCog = (v != false);

            // Toggle items (IDs must match Menu2SampleSubMenuDelegate)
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
                strDrawPolarCog, {:enabled=>strShow, :disabled=>strHide}, "idDrawPolarCogPlot", bDrawPolarCog,
                {:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));

            // Push submenu; actual persistence happens in Menu2SampleSubMenuDelegate
            WatchUi.pushView(settingsMenu, new Menu2SampleSubMenuDelegate(), WatchUi.SLIDE_UP);
            return;
        }
    }

    // Purpose : Close this Menu2 and return to previous view.
    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

// ============================================================================
// Settings submenu delegate (toggle persistence)
// ============================================================================
// Purpose : Persist toggles after they flip (flip happens before onSelect).
class Menu2SampleSubMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        // ToggleMenuItem flips state BEFORE this callback (API spec).
        var id = item.getId();
        if (id == null) { return; }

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
