// ============================================================================
// TackingMasterApp.mc  (bata.2)
// ----------------------------------------------------------------------------
// Purpose  : Application entry point for TackingMaster.
// Precond. : Device runtime provides WatchUi and Position modules.
// Side fx  : Starts/Stops location listener; forwards Position.Info to View.
// Notes    : Storage-backed UI state is initialized/read in the View
//            (single source of truth: Application.Storage).
// ============================================================================

using Toybox.Application;                    // for AppBase.initialize()
using Toybox.Application as Application;     // guideline: always alias Application
using Toybox.WatchUi;
using Toybox.System as System;
using Toybox.Position as Position;

// Main application class
class TackingMasterApp extends Application.AppBase {

    var m_TackingMasterView;
    var m_TackingMasterDelegate;

    // Purpose : Standard base-class initialization.
    // Side fx : None.
    function initialize() {
        AppBase.initialize(); // Alternatively: Application.AppBase.initialize();
    }

    // Purpose : Start services when the app launches.
    // Side fx : Starts continuous location updates and registers onPosition().
    // Note    : Storage defaults are resolved in View.onUpdate()
    //           to avoid duplicate writes and ensure consistency.
    function onStart(state) {
        Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
    }

    // Purpose : Stop services when the app exits.
    // Side fx : Turns off location updates.
    function onStop(state) {
        Position.enableLocationEvents(Position.LOCATION_DISABLE, null);
    }

    // Purpose : Receive GPS updates and pass them to the View.
    // Side fx : View.setPosition() will request a UI update internally.
    function onPosition(info as Position.Info) as Void {
        if (m_TackingMasterView != null) {
            m_TackingMasterView.setPosition(info);
        }
    }

    // Purpose : Create and return the initial View + Behavior delegate pair.
    function getInitialView() {
        m_TackingMasterView     = new TackingMasterView();
        m_TackingMasterDelegate = new TackingMasterDelegate();
        return [ m_TackingMasterView, m_TackingMasterDelegate ];
    }
}
