// TackingMasterMenuDelegate.mc

using Toybox.WatchUi;
using Toybox.System;
using Toybox.Position as Position;
using Toybox.Math;


// Find COG / Heading
//===================
function getCOG() {
    var positionInfo = Position.getInfo();
    if (positionInfo != null && positionInfo.heading != null) {
        return (positionInfo.heading) / Math.PI * 180;
    }
    return 0;
}


class TackingMasterMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {
        if( item.getId().equals("idSetPortWD") ) {
            // When the toggle menu item is selected, push a new menu that demonstrates
            // left and right toggles with automatic substring toggles.
            //Set port tack
//            System.println("TackingMasterMenuDelegate::onSelect() - idSetPortWD");
	        var COG = getCOG();
	        var WindDirection = COG-45;
        	Application.Storage.setValue("WindDirection", WindDirection);
	        WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;
        } else if ( item.getId().equals("idSetStarbWD") ) {
            //Set starboard tack
//          System.println("TackingMasterMenuDelegate::onSelect() - idSetStarbWD");
	        var COG = getCOG();
	        var WindDirection = COG+45;
        	Application.Storage.setValue("WindDirection", WindDirection);
	        WatchUi.popView(WatchUi.SLIDE_DOWN);
            return;
        } else if ( item.getId().equals("idSettings") ) {
//          System.println("TackingMasterMenuDelegate::onSelect() - idSettings");
            var settingsMenu = new WatchUi.Menu2({:title=>WatchUi.loadResource(Rez.Strings.menu_label_Settings)});

			//Get string resources for Settings-menu
			var strDrawBoat = WatchUi.loadResource(Rez.Strings.menu_label_DrawBoat);
			var strShow = WatchUi.loadResource(Rez.Strings.menu_label_Show);
			var strHide = WatchUi.loadResource(Rez.Strings.menu_label_Hide);
			var strDrawNWSE = WatchUi.loadResource(Rez.Strings.menu_label_DrawNWSE);
			var strDrawSpeedPlot = WatchUi.loadResource(Rez.Strings.menu_label_DrawSpeedPlot);
			var strDrawPolarCogPlot = WatchUi.loadResource(Rez.Strings.menu_label_DrawPolarCogPlot);

            // Load current toggles (normalize to Boolean)
            // NOTE: Storage may return Null; treat anything other than 'false' as 'true'
            var bDrawBoat        = (Application.Storage.getValue("DrawBoat")        != false);
            var bDrawNWSE        = (Application.Storage.getValue("DrawNWSE")        != false);
            var bDrawSpeedPlot   = (Application.Storage.getValue("DrawSpeedPlot")   != false);
            var bDrawPolarCogPlot= (Application.Storage.getValue("DrawPolarCogPlot")!= false);

            // Build the settings menu first
    		settingsMenu.addItem(new WatchUi.ToggleMenuItem(strDrawBoat,         {:enabled=>strShow, :disabled=>strHide}, "idDrawBoat",        bDrawBoat,        {:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));
            settingsMenu.addItem(new WatchUi.ToggleMenuItem(strDrawNWSE,         {:enabled=>strShow, :disabled=>strHide}, "idDrawNWSE",        bDrawNWSE,        {:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));
            settingsMenu.addItem(new WatchUi.ToggleMenuItem(strDrawSpeedPlot,    {:enabled=>strShow, :disabled=>strHide}, "idDrawSpeedPlot",   bDrawSpeedPlot,   {:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));
            settingsMenu.addItem(new WatchUi.ToggleMenuItem(strDrawPolarCogPlot, {:enabled=>strShow, :disabled=>strHide}, "idDrawPolarCogPlot",bDrawPolarCogPlot,{:alignment=>WatchUi.MenuItem.MENU_ITEM_LABEL_ALIGN_LEFT}));

            // ...then push the submenu ONCE.
			WatchUi.pushView(settingsMenu, new Menu2SampleSubMenuDelegate(), WatchUi.SLIDE_UP);
            return;
        }
        return;
    }
    
    function onBack() {
//        System.println("TackingMasterMenuDelegate::onBack()");
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

}


//This is the menu input delegate shared by all the basic sub-menus in the application
class Menu2SampleSubMenuDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item) {

        //Draw Boat
        var MenuItem = item.getId();
 //       System.println("Menu2SampleSubMenuDelegate::onSelect() - iD=" + MenuItem + " enabled=" + item.isEnabled() );
        var toggle = item as WatchUi.ToggleMenuItem;
        if (MenuItem.equals("idDrawBoat")) {
        	Application.Storage.setValue("DrawBoat", toggle.isEnabled());
        } else if (MenuItem.equals("idDrawNWSE")) {
        	Application.Storage.setValue("DrawNWSE", toggle.isEnabled());
        } else if (MenuItem.equals("idDrawSpeedPlot")) {
        	Application.Storage.setValue("DrawSpeedPlot", toggle.isEnabled());
        } else if (MenuItem.equals("idDrawPolarCogPlot")) {
        	Application.Storage.setValue("DrawPolarCogPlot", toggle.isEnabled());
        }

        WatchUi.requestUpdate();
    }

    function onBack() {
//        System.println("Menu2SampleSubMenuDelegate::onBack()");
        // Pop only this submenu. The parent menu remains on the stack.
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        // Optional: request a redraw of the parent menu/view
        // WatchUi.requestUpdate();
    }

    function onDone() {
        System.println("Menu2SampleSubMenuDelegate::onDone()");
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}
