// TackingMasterApp.mc
using Toybox.Application;
using Toybox.WatchUi;
using Toybox.System as System;
using Toybox.Application as App;
using Toybox.Position as Position;

//Main master-class
class TackingMasterApp extends Application.AppBase {

	var m_TackingMasterView;
	var m_TackingMasterDelegate;


    function initialize() {
        AppBase.initialize();
    }

    // onStart() is called on application start up 
    function onStart(state) {
//        System.println("TackingMasterView.onUpdate"); 

        //Start GPS
        Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));

		// read our settings
		var WindDirection = Application.Storage.getValue("WindDirection");
        if (WindDirection == null) {
            WindDirection = 180;
            Application.Storage.setValue("WindDirection", WindDirection);
        }

    }

    // onStop() is called when your application is exiting
    function onStop(state) {

        //Stop GPS
    	// Save settings to next time
		Position.enableLocationEvents(Position.LOCATION_DISABLE, null);

    }

    function onPosition(info as Position.Info) as Void {
        if (m_TackingMasterView != null) {
            m_TackingMasterView.setPosition(info);
        }
    }
	
    // Return the initial view of your application here
    function getInitialView() {
		m_TackingMasterView = new TackingMasterView();
		m_TackingMasterDelegate = new TackingMasterDelegate();

        return [ m_TackingMasterView, m_TackingMasterDelegate ];
    }

}
