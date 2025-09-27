// TackingMasterDelegate.mc  (full replacement)
// Robust input handling for vivoactive 6 (2 buttons + touch):
// - High-level behaviors (onSelect/onNextPage/onPreviousPage/onBack/onActionMenu)
// - Low-level touch events (onTap/onSwipe) as fallback
// This makes taps and swipes work even on devices that don't fully map to behaviors.

using Toybox.WatchUi;
using Toybox.System as System;
using Toybox.Application as Application;
using Toybox.Position as Position;
using Toybox.Math as Math;
using Toybox.Lang as Lang;
using Toybox.Graphics;

// ------------------------------------
// Float-safe angle normalization
// (No '%' operator: some VMs reject Float % Float)
// ------------------------------------
function normalizeAngle(deg as Lang.Float) as Lang.Float {
    var turns = Math.floor(deg / 360.0);
    var a = deg - (turns * 360.0);
    if (a < 0.0) { a += 360.0; }
    return a;
}

// -----------------------------------------------------------
// Fallback Menu2 title drawable (define here ONLY, not elsewhere)
// -----------------------------------------------------------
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

// -----------------------------------------------------------
// Action Menu delegate: handles action selection
// -----------------------------------------------------------
class TackingMasterActionMenuDelegate extends WatchUi.ActionMenuDelegate {

    function initialize() { ActionMenuDelegate.initialize(); }

    function onSelect(item as WatchUi.ActionMenuItem) {
        var id = item.getId(); // Lang.Object or Null

        // --- Settings: open Menu2 toggles ---
        if (id != null && id.equals("idSettings")) {
            var settingsMenu = new WatchUi.Menu2({:title=>WatchUi.loadResource(Rez.Strings.menu_label_Settings)});
            // ...（ToggleMenuItem を追加して）
            WatchUi.pushView(settingsMenu, new Menu2SampleSubMenuDelegate(), WatchUi.SLIDE_UP);
            return;
        }

        // --- Quick Toggles from Action Menu ---
        if (id != null && id.equals("idToggleBoat")) {
            var v = (Application.Storage.getValue("DrawBoat") != false);
            Application.Storage.setValue("DrawBoat", !v);
            WatchUi.requestUpdate();
            return;
        } else if (id != null && id.equals("idToggleNWSE")) {
            var v2 = (Application.Storage.getValue("DrawNWSE") != false);
            Application.Storage.setValue("DrawNWSE", !v2);
            WatchUi.requestUpdate();
            return;
        } else if (id != null && id.equals("idToggleSpeed")) {
            var v3 = (Application.Storage.getValue("DrawSpeedPlot") != false);
            Application.Storage.setValue("DrawSpeedPlot", !v3);
            WatchUi.requestUpdate();
            return;
        } else if (id != null && id.equals("idTogglePolar")) {
            var v4 = (Application.Storage.getValue("DrawPolarCogPlot") != false);
            Application.Storage.setValue("DrawPolarCogPlot", !v4);
            WatchUi.requestUpdate();
            return;
        }

        // --- Set Wind to COG ±45° ---
        if (id != null && (id.equals("idSetPortWD") || id.equals("idSetStarbWD"))) {
            var info = Position.getInfo();
            var cog = 0.0;
            if (info != null && info.heading != null) {
                cog = info.heading / Math.PI * 180.0;
            }
            var wd = id.equals("idSetPortWD") ? (cog - 45.0) : (cog + 45.0);
            Application.Storage.setValue("WindDirection", normalizeAngle(wd)); // あなたの normalizeAngle() を使用
            WatchUi.requestUpdate();
            return;
        }
    }

    function onBack() {
        // Action Menu auto-dismisses on back; nothing to do.
    }
}

// -------------------------------------------------------------------
// Main behavior delegate: robust input handling (behaviors + raw touch)
// -------------------------------------------------------------------
class TackingMasterDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }

    // ===== High-level behaviors =====================================

    // Tap or Start/Enter → open Action Menu
    function onSelect() as Lang.Boolean {
        return showQuickActionMenu();
    }

    // Action Menu indicator pressed → open Action Menu (supported devices)
    function onActionMenu() as Lang.Boolean {
        return showQuickActionMenu();
    }

    // Next/Previous Page → Wind ±5°  (typically swipe up/down or down/up key)
    function onNextPage() as Lang.Boolean {
        adjustWind(+5);
        return true;
    }
    function onPreviousPage() as Lang.Boolean {
        adjustWind(-5);
        return true;
    }

    // Some devices with MENU key: map to Action Menu
    function onMenu() as Lang.Boolean {
        return showQuickActionMenu();
    }

    // Back: let the system handle default behavior (pop/exit)
    function onBack() as Lang.Boolean {
        return false;
    }

    // ===== Low-level inputs (fallbacks) ===============================

    // Deliver Action Menu on any tap (defensive against devices that don't map tap→onSelect)
    function onTap(evt as WatchUi.ClickEvent) as Lang.Boolean {
        // CLICK_TYPE_TAP should normally map to onSelect in BehaviorDelegate,
        // but handle it here as well to be safe.
        return showQuickActionMenu();
    }

    // Map swipe up/down to Wind ±5°. Do not eat right-swipe (often "back").
    function onSwipe(evt as WatchUi.SwipeEvent) as Lang.Boolean {
        var dir = evt.getDirection();
        if (dir == WatchUi.SWIPE_UP)    { adjustWind(+5); return true; }
        if (dir == WatchUi.SWIPE_DOWN)  { adjustWind(-5); return true; }
        // Left/right: return false so device-specific behaviors (e.g., back) can proceed
        return false;
    }

    // Legacy physical keys (button-rich devices)
    function onKey(keyEvent as WatchUi.KeyEvent) as Lang.Boolean {
        var key = keyEvent.getKey();
        if (key == KEY_UP)    { adjustWind(+5); return true; }
        if (key == KEY_DOWN)  { adjustWind(-5); return true; }
        if (key == KEY_ENTER) { showQuickActionMenu(); return true; }
        if (key == KEY_MENU)  { showQuickActionMenu(); return true; }
        if (key == KEY_ESC)   { return false; } // propagate to default "back"
        return false;
    }

    // ------------------
    // Helpers
    // ------------------
    function adjustWind(delta as Lang.Number) {
        var wd = Application.Storage.getValue("WindDirection");
        if (wd == null) { wd = 0; }
        wd = normalizeAngle(wd + delta);
        Application.Storage.setValue("WindDirection", wd);
        WatchUi.requestUpdate();
    }

    function showQuickActionMenu() as Lang.Boolean {
        // Prefer Action Menu; fall back to Menu2 when not supported
        try {
            var am = new WatchUi.ActionMenu(null);

            // OK: identifier is the 2nd argument
            am.addItem(new WatchUi.ActionMenuItem(
                {:label=>WatchUi.loadResource(Rez.Strings.menu_label_Settings)}, "idSettings"));

            am.addItem(new WatchUi.ActionMenuItem({:label=>"Toggle Boat"},  "idToggleBoat"));
            am.addItem(new WatchUi.ActionMenuItem({:label=>"Toggle NWSE"},  "idToggleNWSE"));
            am.addItem(new WatchUi.ActionMenuItem({:label=>"Toggle Speed"}, "idToggleSpeed"));
            am.addItem(new WatchUi.ActionMenuItem({:label=>"Toggle Polar"}, "idTogglePolar"));

            // 風向合わせ込み
            am.addItem(new WatchUi.ActionMenuItem(
                {:label=>WatchUi.loadResource(Rez.Strings.menu_label_Port)},  "idSetPortWD"));
            am.addItem(new WatchUi.ActionMenuItem(
                {:label=>WatchUi.loadResource(Rez.Strings.menu_label_Starb)}, "idSetStarbWD"));

            WatchUi.showActionMenu(am, new TackingMasterActionMenuDelegate());
            return true;
        } catch(e) {
            // Fallback legacy menu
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
