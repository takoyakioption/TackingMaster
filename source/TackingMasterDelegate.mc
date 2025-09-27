// ============================================================================
// TackingMasterDelegate.mc  (bata.2)
// ----------------------------------------------------------------------------
// Purpose : Robust input handling + Action Menu / Menu2 fallback.
//           - High-level behaviors (select/next/previous/back/actionMenu/menu)
//           - Low-level touch (tap/swipe) fallback
//           - Action Menu with IDs (2nd arg) and safe .equals() comparisons
// Notes   :
//   * Angle normalization uses normalize360f/normalize360i from TackingMasterMath.mc
//   * Storage is the single source of truth; write defaults on read when missing
//   * Return true only when we actually consume an event (contract).
// ============================================================================

using Toybox.WatchUi;
using Toybox.System as System;
using Toybox.Application as Application;
using Toybox.Position as Position;
using Toybox.Math as Math;
using Toybox.Lang as Lang;
using Toybox.Graphics;

// ---------------------------------------------------------------------------
// DrawableMenuTitle
// ---------------------------------------------------------------------------
// Purpose    : Custom title drawable for legacy Menu2.
// Precond.   : Rez contains Strings.menu_label_Menu and Drawables.LauncherIcon.
// Side fx    : None.
// Rationale  : Keep this class defined only in this file (no redefinitions).
class DrawableMenuTitle extends WatchUi.Drawable {
    var mIsTitleSelected = false;

    function initialize() { Drawable.initialize({}); }

    function setSelected(isTitleSelected) { mIsTitleSelected = isTitleSelected; }

    function draw(dc) {
        var spacing = 2;
        var strMenu = WatchUi.loadResource(Rez.Strings.menu_label_Menu);
        var appIcon = WatchUi.loadResource(Rez.Drawables.LauncherIcon);
        var bitmapW = appIcon.getWidth();
        var labelW  = dc.getTextWidthInPixels(strMenu, Graphics.FONT_MEDIUM);

        var bitmapX = (dc.getWidth() - (bitmapW + spacing + labelW)) / 2;
        var bitmapY = (dc.getHeight() - appIcon.getHeight()) / 2;
        var labelX  = bitmapX + bitmapW + spacing;
        var labelY  = dc.getHeight() / 2;

        var bkColor = mIsTitleSelected ? Graphics.COLOR_BLUE : Graphics.COLOR_BLACK;
        dc.setColor(bkColor, bkColor);
        dc.clear();

        dc.drawBitmap(bitmapX, bitmapY, appIcon);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(labelX, labelY, Graphics.FONT_MEDIUM, strMenu,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

// ---------------------------------------------------------------------------
// TackingMasterActionMenuDelegate
// ---------------------------------------------------------------------------
// Purpose    : Handle selection from Action Menu (quick toggles & settings).
// Precond.   : Items are created with IDs (2nd arg) in showQuickActionMenu().
// Side fx    : Writes to Application.Storage and requests UI updates.
class TackingMasterActionMenuDelegate extends WatchUi.ActionMenuDelegate {

    function initialize() { ActionMenuDelegate.initialize(); }

    function onSelect(item as WatchUi.ActionMenuItem) {
        var id = item.getId(); // may be Null

        // --- Settings → open Menu2 toggles (built here) ---------------------
        if (id != null && id.equals("idSettings")) {
            var settingsMenu = new WatchUi.Menu2({
                :title => WatchUi.loadResource(Rez.Strings.menu_label_Settings),
                :focus => 0
            });

            // Optional footer (guard older firmwares)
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

            // Build toggle items (IDs must match Menu2SampleSubMenuDelegate)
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

            // Push submenu; persistence of toggles happens in Menu2SampleSubMenuDelegate
            WatchUi.pushView(settingsMenu, new Menu2SampleSubMenuDelegate(), WatchUi.SLIDE_UP);
            return;
        }

        // --- Quick Toggles from Action Menu ---------------------------------
        if (id != null && id.equals("idToggleBoat")) {
            var v = Application.Storage.getValue("DrawBoat");
            if (v == null) { v = true; } // default
            Application.Storage.setValue("DrawBoat", !v);
            WatchUi.requestUpdate();
            return;
        } else if (id != null && id.equals("idToggleNWSE")) {
            var v2 = Application.Storage.getValue("DrawNWSE");
            if (v2 == null) { v2 = false; } // default
            Application.Storage.setValue("DrawNWSE", !v2);
            WatchUi.requestUpdate();
            return;
        } else if (id != null && id.equals("idToggleSpeed")) {
            var v3 = Application.Storage.getValue("DrawSpeedPlot");
            if (v3 == null) { v3 = true; } // default
            Application.Storage.setValue("DrawSpeedPlot", !v3);
            WatchUi.requestUpdate();
            return;
        } else if (id != null && id.equals("idTogglePolar")) {
            var v4 = Application.Storage.getValue("DrawPolarCogPlot");
            if (v4 == null) { v4 = false; } // default
            Application.Storage.setValue("DrawPolarCogPlot", !v4);
            WatchUi.requestUpdate();
            return;
        }

        // --- Set Wind to COG ±45° -------------------------------------------
        if (id != null && (id.equals("idSetPortWD") || id.equals("idSetStarbWD"))) {
            var info = Position.getInfo();
            var cog = 0.0;
            if (info != null && info.heading != null) {
                cog = info.heading / Math.PI * 180.0; // radians → deg
            }
            var wd = id.equals("idSetPortWD") ? (cog - 45.0) : (cog + 45.0);
            // store as Long [0..359]
            Application.Storage.setValue("WindDirection", normalize360i(wd));
            WatchUi.requestUpdate();
            return;
        }
    }

    function onBack() {
        // Action Menu auto-dismisses on back; nothing to do.
    }
}

// ---------------------------------------------------------------------------
// TackingMasterDelegate (BehaviorDelegate)
// ---------------------------------------------------------------------------
// Purpose    : Map device inputs (keys, tap, swipe) to app behaviors.
// Precond.   : View listens to Storage changes and requests updates on its own.
// Side fx    : Writes to Storage, opens Action Menu or Menu2 as needed.
class TackingMasterDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }

    // Tap or Start/Enter → open Action Menu
    function onSelect() as Lang.Boolean {
        return showQuickActionMenu();
    }

    // Action Menu indicator (supported devices)
    function onActionMenu() as Lang.Boolean {
        return showQuickActionMenu();
    }

    // Next/Previous Page → Wind ±5°
    function onNextPage() as Lang.Boolean {
        adjustWind(+5);
        return true;
    }

    function onPreviousPage() as Lang.Boolean {
        adjustWind(-5);
        return true;
    }

    // MENU key → Action Menu (button-rich devices)
    function onMenu() as Lang.Boolean {
        return showQuickActionMenu();
    }

    // Back: let OS handle default pop/exit
    function onBack() as Lang.Boolean {
        return false;
    }

    // Low-level tap fallback (some devices may not map tap→onSelect)
    function onTap(evt as WatchUi.ClickEvent) as Lang.Boolean {
        return showQuickActionMenu();
    }

    // Swipe up/down → Wind ±5°, left/right: do not eat (back etc.)
    function onSwipe(evt as WatchUi.SwipeEvent) as Lang.Boolean {
        var dir = evt.getDirection();
        if (dir == WatchUi.SWIPE_UP)    { adjustWind(+5); return true; }
        if (dir == WatchUi.SWIPE_DOWN)  { adjustWind(-5); return true; }
        return false;
    }

    // Physical keys (legacy devices)
    function onKey(keyEvent as WatchUi.KeyEvent) as Lang.Boolean {
        var key = keyEvent.getKey();
        if (key == WatchUi.KEY_UP)    { adjustWind(+5); return true; }
        if (key == WatchUi.KEY_DOWN)  { adjustWind(-5); return true; }
        if (key == WatchUi.KEY_ENTER) { showQuickActionMenu(); return true; }
        if (key == WatchUi.KEY_MENU)  { showQuickActionMenu(); return true; }
        if (key == WatchUi.KEY_ESC)   { return false; } // propagate to default "back"
        return false;
    }

    // -----------------------------------------------------------------------
    // Helpers
    // -----------------------------------------------------------------------

    // Purpose : Adjust wind by delta degrees and persist as Long [0..359].
    // Side fx : Writes to Storage; triggers immediate UI update.
    function adjustWind(delta as Lang.Number) {
        var wd = Application.Storage.getValue("WindDirection");
        if (wd == null) {
            wd = 100; // default and persist
            Application.Storage.setValue("WindDirection", wd);
        }
        var newWd = normalize360i(wd.toFloat() + delta.toFloat()); // Long [0..359]
        Application.Storage.setValue("WindDirection", newWd);
        WatchUi.requestUpdate();
    }

    // Purpose : Open Action Menu; fall back to legacy Menu2 on error.
    // Returns : true when menu is shown/attempted; false never (we handle it).
    function showQuickActionMenu() as Lang.Boolean {
        try {
            var am = new WatchUi.ActionMenu(null);

            // IDs are passed as the 2nd argument (per API)
            am.addItem(new WatchUi.ActionMenuItem(
                {:label=>WatchUi.loadResource(Rez.Strings.menu_label_Settings)}, "idSettings"));

            am.addItem(new WatchUi.ActionMenuItem({:label=>"Toggle Boat"},  "idToggleBoat"));
            am.addItem(new WatchUi.ActionMenuItem({:label=>"Toggle NWSE"},  "idToggleNWSE"));
            am.addItem(new WatchUi.ActionMenuItem({:label=>"Toggle Speed"}, "idToggleSpeed"));
            am.addItem(new WatchUi.ActionMenuItem({:label=>"Toggle Polar"}, "idTogglePolar"));

            // Wind alignment ±45°
            am.addItem(new WatchUi.ActionMenuItem(
                {:label=>WatchUi.loadResource(Rez.Strings.menu_label_Port)},  "idSetPortWD"));
            am.addItem(new WatchUi.ActionMenuItem(
                {:label=>WatchUi.loadResource(Rez.Strings.menu_label_Starb)}, "idSetStarbWD"));

            WatchUi.showActionMenu(am, new TackingMasterActionMenuDelegate());
            return true;
        } catch(e) {
            // Fallback legacy Menu2 (basic first-level items)
            var menu = new WatchUi.Menu2({:title=>new DrawableMenuTitle()});
            menu.addItem(new WatchUi.MenuItem(
                WatchUi.loadResource(Rez.Strings.menu_label_Port),
                WatchUi.loadResource(Rez.Strings.menu_label_Set_Direction),
                "idSetPortWD", null));
            menu.addItem(new WatchUi.MenuItem(
                WatchUi.loadResource(Rez.Strings.menu_label_Starb),
                WatchUi.loadResource(Rez.Strings.menu_label_Set_Direction),
                "idSetStarbWD", null));
            menu.addItem(new WatchUi.MenuItem(
                WatchUi.loadResource(Rez.Strings.menu_label_Settings),
                null, "idSettings", null));

            WatchUi.pushView(menu, new TackingMasterMenuDelegate(), WatchUi.SLIDE_UP);
            return true;
        }
    }
}
