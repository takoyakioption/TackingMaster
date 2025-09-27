// ============================================================================
// TackingMasterView.mc
// ----------------------------------------------------------------------------
// Purpose:
//   Render the top screen (wind, boat, COG/SOG, plots). States that affect
//   drawing (WindDirection, DrawBoat/NWSE/Speed/Polar) are reloaded from
//   Application.Storage on every onUpdate() so Action Menu toggles reflect
//   immediately without leaving the app.
// ----------------------------------------------------------------------------
// Notes:
//   - Call WatchUi.requestUpdate() right after changing any Storage value.
//   - Angle normalization avoids '%' (float-safe for Monkey C).
//   - WindDirection & laylines are kept as integers (Long).
//   - COG (m_COG_deg) remains float, same as the original behavior.
//   - A 1 Hz timer keeps the view fresh for time/position updates.
// ============================================================================

using Toybox.WatchUi;
using Toybox.System as System;
using Toybox.Graphics;
using Toybox.Application as App;
using Toybox.Timer;
using Toybox.Position;
using Toybox.Math;

// ---------------------------------------------------------------------------
// normalize360f
// ---------------------------------------------------------------------------
// Float-safe normalization to [0, 360) WITHOUT using '%'.
// Works for negative or multi-rotation values.
function normalize360f(deg) {
    var a = deg - 360.0 * Math.floor(deg / 360.0);
    if (a < 0)      { a += 360.0; }
    if (a >= 360.0) { a -= 360.0; }
    return a; // float
}

// ---------------------------------------------------------------------------
// normalize360i
// ---------------------------------------------------------------------------
// Integer (Long) normalization to [0, 359]. Rounds to nearest degree.
// Uses normalize360f internally and then converts to Long.
function normalize360i(deg) {
    var a = normalize360f(deg);
    var r = Math.round(a).toLong(); // 0..360
    if (r >= 360) { r -= 360; }
    if (r < 0)    { r += 360; }
    return r; // Long
}

// ---------------------------------------------------------------------------
// reduse_deg (legacy alias)
// ---------------------------------------------------------------------------
// Kept for backward compatibility: returns float-normalized angle [0, 360).
function reduse_deg(deg) {
    return normalize360f(deg);
}

class TackingMasterView extends WatchUi.View {

    // -----------------------------
    // Member variables
    // -----------------------------
    var m_timer as Timer.Timer;

    var m_screenShape;
    var m_width;
    var m_height;

    // Wind parameters (integers for screen labels)
    var m_TackAngle = 90;          // total tack angle in degrees
    var m_WindDirection;           // Long 0..359
    var m_WindDirStarboard;        // Long 0..359 (wind + tack/2)
    var m_WindDirPort;             // Long 0..359 (wind - tack/2)

    // Position/Speed
    var m_posnInfo = null;         // last Position.Info
    var m_COG_deg;                 // float 0..360
    var m_Speed_kn;                // float knots

    // UI toggles (read from Storage)
    var m_bDrawBoat;
    var m_bDrawNWSE;
    var m_bDrawSpeedPlot;
    var m_bDrawOrthogonalCogPlot;  // currently fixed false (legacy feature)
    var m_bDrawPolarCogPlot;

    // Drawing parameters / state
    var m_CogDotSize = 8;
    var m_boatScale = 1.2;

    // Dynamics (history buffers)
    // For watches with watchdog_count=120000, TackingMasterDynamics <= 110 is suggested.
    var m_SpeedHistory = new TackingMasterDynamics(100, false); // standard 120 (2 min)
    var m_CogHistory   = new TackingMasterDynamics(100, true);  // standard 120 (2 min)

    // Previous line origin (for helper drawing funcs)
    var prevX = 0;
    var prevY = 0;

    // -----------------------------------------------------------------------
    // initialize
    // -----------------------------------------------------------------------
    // One-time setup when this View is instantiated. Create timer and cache
    // static device settings. Do NOT cache Storage-backed toggles here to
    // avoid stale UI; they will be synced in onUpdate().
    function initialize() {
        View.initialize();

        m_timer = new Timer.Timer();
        m_screenShape = System.getDeviceSettings().screenShape;

        // Ensure WindDirection has a sensible initial value in Storage.
        var wd = App.Storage.getValue("WindDirection");
        if (wd == null) {
            wd = 100; // app default
            App.Storage.setValue("WindDirection", wd);
        }

        // Safe initial defaults; real values are synced in onUpdate().
        m_bDrawBoat              = true;
        m_bDrawNWSE              = false;
        m_bDrawSpeedPlot         = true;
        m_bDrawPolarCogPlot      = false;
        m_bDrawOrthogonalCogPlot = false;
    }

    // -----------------------------------------------------------------------
    // onLayout
    // -----------------------------------------------------------------------
    // Load layout resources. Called when the view’s layout is being set up.
    function onLayout(dc) {
        setLayout(Rez.Layouts.MainLayout(dc));
    }

    // -----------------------------------------------------------------------
    // onTimer
    // -----------------------------------------------------------------------
    // Timer callback fired once per second to request a redraw so that live
    // data (time/position/speed) keeps updating even without user interaction.
    function onTimer() as Void {
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // onShow
    // -----------------------------------------------------------------------
    // Called when the View is brought to the foreground.
    // Start the timer and force an initial update.
    function onShow() {
        m_timer.stop();
        m_timer.start(method(:onTimer), 1000, true); // 1 Hz refresh
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // setPosition
    // -----------------------------------------------------------------------
    // Accept latest Position.Info pushed from controller and request redraw.
    function setPosition(info) {
        m_posnInfo = info;
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // syncStateFromStorage
    // -----------------------------------------------------------------------
    // Pull the latest values from Application.Storage and derive wind-related
    // angles. Called at the start of onUpdate() so that toggles changed via
    // Action Menu are reflected immediately.
    function syncStateFromStorage() {
        // WindDirection (default 100 deg, persist default if missing)
        var wd = App.Storage.getValue("WindDirection");
        if (wd == null) {
            wd = 100;
            App.Storage.setValue("WindDirection", wd);
        }

        // Force integer (Long) for wind direction and laylines
        var wdInt = Math.round(wd).toLong();
        m_WindDirection = normalize360i(wdInt);

        var tackHalf = Math.round(m_TackAngle / 2).toLong(); // e.g., 45
        m_WindDirStarboard = normalize360i(m_WindDirection + tackHalf);
        m_WindDirPort      = normalize360i(m_WindDirection - tackHalf);

        // Visibility toggles (defaults chosen to preserve current behavior)
        var v;

        v = App.Storage.getValue("DrawBoat");
        m_bDrawBoat = (v == null) ? true : v;

        v = App.Storage.getValue("DrawNWSE");
        m_bDrawNWSE = (v == null) ? false : v;

        v = App.Storage.getValue("DrawSpeedPlot");
        m_bDrawSpeedPlot = (v == null) ? true : v;

        v = App.Storage.getValue("DrawPolarCogPlot");
        m_bDrawPolarCogPlot = (v == null) ? false : v;

        // Orthogonal plot is currently a fixed feature toggle in code
        m_bDrawOrthogonalCogPlot = false;
    }

    // -----------------------------------------------------------------------
    // onUpdate
    // -----------------------------------------------------------------------
    // Main drawing routine. Runs each time the view needs to redraw.
    // Steps:
    // 1) Let the base class render layout.
    // 2) Sync state from Storage (wind & toggles) for immediate reflection.
    // 3) Read latest COG/SOG from last Position.Info.
    // 4) Draw UI layers (ticks, cardinal letters, boat, laylines, plots, data).
    function onUpdate(dc) {
        m_width  = dc.getWidth();
        m_height = dc.getHeight();

        // Draw base layout first.
        View.onUpdate(dc);

        // Always read the latest wind & toggles from Storage.
        syncStateFromStorage();

        // Compute COG and SOG (fallback to zeros if no fix yet).
        if (m_posnInfo != null) {
            // Position.Info.heading is radians; convert to degrees and normalize (float).
            m_COG_deg  = normalize360f((m_posnInfo.heading) / Math.PI * 180.0);
            m_Speed_kn = m_posnInfo.speed * 1.9438444924406; // m/s -> knots
        } else {
            m_COG_deg  = 0;
            m_Speed_kn = 0;
        }

        // Update histories (basic sanity ranges to avoid junk).
        if (m_Speed_kn > -0.000001 && m_Speed_kn < 99.9) {
            m_SpeedHistory.push(m_Speed_kn);
        }
        m_CogHistory.push(m_COG_deg);

        // --- Drawing sequence ------------------------------------------------

        // 1) Ticks around the edge
        drawHashMarks(dc);

        // 2) Cardinal letters (N/E/S/W) relative to wind if enabled
        drawNorth(dc);

        // 3) Boat silhouette if enabled
        drawBoat(dc);

        // 4) Laylines centered on wind direction
        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_BLACK);
        dc.setPenWidth(2);
        moveToOrigoC(dc, -m_width * Math.sin(Math.PI / 4), -m_height * Math.sin(Math.PI / 4));
        lineToOrigoC(dc, 0, 0);
        lineToOrigoC(dc,  m_width * Math.sin(Math.PI / 4), -m_height * Math.sin(Math.PI / 4));
        dc.drawArc(m_width/2, m_height/2, m_height/2 - 20,
                   Graphics.ARC_CLOCKWISE,
                   180 - m_TackAngle/2, m_TackAngle/2);

        // 5) Wind direction labels (integers)
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.drawText(m_width/2,     m_height/2 - 115, Graphics.FONT_TINY,  m_WindDirection,    Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(m_width/5,     m_height/2 - 70,  Graphics.FONT_TINY,  m_WindDirPort,      Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(m_width/5 * 4, m_height/2 - 70,  Graphics.FONT_TINY,  m_WindDirStarboard, Graphics.TEXT_JUSTIFY_RIGHT);

        // 6) COG plot(s)
        drawCogPlot(dc);

        // 7) COG dot on circumference
        drawCogDot(dc);

        // 8) Speed plot / text
        drawSpeedPlot(dc);

        // 9) COG value inside a circle
        var fontHeight = dc.getFontHeight(Graphics.FONT_TINY);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillCircle(m_width/2, m_height/2, 25);
        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_BLUE);
        dc.drawCircle(m_width/2, m_height/2, 25);
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_BLACK);
        dc.drawText(m_width/2, m_height/2 - fontHeight/2, Graphics.FONT_TINY, m_COG_deg.toNumber(), Graphics.TEXT_JUSTIFY_CENTER);

        // 10) Time text
        var myTime = System.getClockTime(); // ClockTime object
        var myTimeText = myTime.hour.format("%02d") + ":" + myTime.min.format("%02d") + ":" + myTime.sec.format("%02d");
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(m_width/2, m_height/2 + 70, Graphics.FONT_XTINY, myTimeText, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // -----------------------------------------------------------------------
    // onHide
    // -----------------------------------------------------------------------
    // Called when the view is removed from the screen. Stop timers and
    // release any resources you explicitly hold (none here besides timer).
    function onHide() {
        m_timer.stop();
    }

    // -----------------------------------------------------------------------
    // drawHashMarks
    // -----------------------------------------------------------------------
    // Draw tick marks around screen edges. Uses different geometry for
    // round vs rectangular screens.
    function drawHashMarks(dc) {
        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);

        if (System.SCREEN_SHAPE_ROUND == m_screenShape) {
            var sX, sY;
            var eX, eY;
            var outerRad = m_width / 2;
            var innerRad = outerRad - 9;

            // Thick tick marks every 10 degrees
            for (var i = 0; i < 2 * Math.PI ; i += (Math.PI / 18)) {
                sY = outerRad + innerRad * Math.sin(i);
                eY = outerRad + outerRad * Math.sin(i);
                sX = outerRad + innerRad * Math.cos(i);
                eX = outerRad + outerRad * Math.cos(i);
                dc.drawLine(sX, sY, eX, eY);
            }

            // Fine tick marks (every ~2 degrees)
            innerRad = outerRad - 5;
            for (var j = 0; j < 2 * Math.PI ; j += (Math.PI / 90)) {
                sY = outerRad + innerRad * Math.sin(j);
                eY = outerRad + outerRad * Math.sin(j);
                sX = outerRad + innerRad * Math.cos(j);
                eX = outerRad + outerRad * Math.cos(j);
                dc.drawLine(sX, sY, eX, eY);
            }
        } else {
            // Rectangular: simple top/bottom ticks at quarter points
            var coords = [0, m_width / 4, (3 * m_width) / 4, m_width];
            for (var k = 0; k < coords.size(); k += 1) {
                var dx = ((m_width / 2.0) - coords[k]) / (m_height / 2.0);
                var upperX = coords[k] + (dx * 10);
                // Upper hash marks
                dc.fillPolygon([[coords[k] - 1, 2], [upperX - 1, 12], [upperX + 1, 12], [coords[k] + 1, 2]]);
                // Lower hash marks
                dc.fillPolygon([[coords[k] - 1, m_height - 2], [upperX - 1, m_height - 12], [upperX + 1, m_height - 12], [coords[k] + 1, m_height - 2]]);
            }
        }
    }

    // -----------------------------------------------------------------------
    // drawNorth
    // -----------------------------------------------------------------------
    // Draw cardinal letters (N/E/S/W) around the circumference relative to the
    // current wind direction. Skips drawing if the toggle is off.
    function drawNorth(dc) {
        if (!m_bDrawNWSE) {
            return;
        }

        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_BLACK);
        var fontHeight = dc.getFontHeight(Graphics.FONT_TINY);

        // Each letter is rotated by wind direction (E is at windDir, etc.)
        var i = -(m_WindDirection + 90) / 180.0 * Math.PI;
        var X = ((m_width / 2) - 20) * Math.cos(i);
        var Y = ((m_height / 2) - 20) * Math.sin(i);
        dc.drawText(X + (m_width / 2), Y + (m_height / 2) - fontHeight/2, Graphics.FONT_TINY, "N", Graphics.TEXT_JUSTIFY_CENTER);

        i = -(m_WindDirection) / 180.0 * Math.PI;
        X = ((m_width / 2) - 20) * Math.cos(i);
        Y = ((m_height / 2) - 20) * Math.sin(i);
        dc.drawText(X + (m_width / 2), Y + (m_height / 2) - fontHeight/2, Graphics.FONT_TINY, "E", Graphics.TEXT_JUSTIFY_CENTER);

        i = -(m_WindDirection - 90) / 180.0 * Math.PI;
        X = ((m_width / 2) - 20) * Math.cos(i);
        Y = ((m_height / 2) - 20) * Math.sin(i);
        dc.drawText(X + (m_width / 2), Y + (m_height / 2) - fontHeight/2, Graphics.FONT_TINY, "S", Graphics.TEXT_JUSTIFY_CENTER);

        i = -(m_WindDirection + 180) / 180.0 * Math.PI;
        X = ((m_width / 2) - 20) * Math.cos(i);
        Y = ((m_height / 2) - 20) * Math.sin(i);
        dc.drawText(X + (m_width / 2), Y + (m_height / 2) - fontHeight/2, Graphics.FONT_TINY, "W", Graphics.TEXT_JUSTIFY_CENTER);
    }

    // -----------------------------------------------------------------------
    // drawCogDot
    // -----------------------------------------------------------------------
    // Draw a dot on the circumference representing current COG relative to
    // wind-aligned screen coordinates.
    function drawCogDot(dc) {
        // Angle placing the dot in wind-relative coordinates
        var i = -(m_WindDirection + 90 - m_COG_deg) / 180.0 * Math.PI;
        var X = ((m_width / 2) - m_CogDotSize) * Math.cos(i);
        var Y = ((m_height / 2) - m_CogDotSize) * Math.sin(i);

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(X + (m_width / 2), Y + (m_height / 2), m_CogDotSize + 2);
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(X + (m_width / 2), Y + (m_height / 2), m_CogDotSize);
    }

    // -----------------------------------------------------------------------
    // drawBoat
    // -----------------------------------------------------------------------
    // Draw a boat silhouette rotated to wind-relative COG. Skips drawing if
    // the DrawBoat toggle is off.
    function drawBoat(dc) {
        if (!m_bDrawBoat) {
            return;
        }

        // Wind-relative rotation (align hull with COG in wind frame)
        var WD = -(m_WindDirection + 90 - m_COG_deg) / 180.0 * Math.PI;
        WD = WD + Math.PI / 2;

        // Boat polygon (local coordinates)
        var arrayBoat = [
            [+  0, - 50], [+  6, - 40], [+ 10, - 30], [+ 13, - 20], [+ 15, - 10],
            [+ 16, -  0], [+ 17, + 20], [+ 17, + 30], [+ 16, + 40], [+ 13, + 50],
            [- 13, + 50], [- 16, + 40], [- 17, + 30], [- 17, + 20], [- 16, -  0],
            [- 15, - 10], [- 13, - 20], [- 10, - 30], [-  6, - 40], [-  0, - 50]
        ];

        // Scale polygon
        m_boatScale = 1.2;
        for (var i = 0; i < arrayBoat.size(); i += 1) {
            arrayBoat[i][0] = arrayBoat[i][0] * m_boatScale;
            arrayBoat[i][1] = arrayBoat[i][1] * m_boatScale;
        }

        var X = arrayBoat[0][0];
        var Y = arrayBoat[0][1];
        var COS = Math.cos(WD);
        var SIN = Math.sin(WD);

        dc.setPenWidth(5);
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);

        moveToOrigoC(dc, (X * COS) - (Y * SIN), (X * SIN) + (Y * COS));
        for (var j = 1; j < arrayBoat.size(); j += 1) {
            X = arrayBoat[j][0];
            Y = arrayBoat[j][1];
            lineToOrigoC(dc, (X * COS) - (Y * SIN), (X * SIN) + (Y * COS));
        }
    }

    // -----------------------------------------------------------------------
    // drawSpeedPlot
    // -----------------------------------------------------------------------
    // Draw speed history plot when enabled; otherwise just draw the SOG text.
    function drawSpeedPlot(dc) {
        var plotWidth  = (m_width / 2) + 5;
        var plotHeight = 35;

        if (m_bDrawSpeedPlot) {
            m_SpeedHistory.drawPlot(10, m_height/2 + 33, plotWidth, plotHeight, dc);

            dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
            dc.drawText(m_width * 0.75, m_height/2 + 33, Graphics.FONT_SMALL,
                        m_Speed_kn.format("%.1f") + " kn", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
            dc.drawText(m_width/2, m_height/2 + 33, Graphics.FONT_SMALL,
                        m_Speed_kn.format("%.1f") + " kn", Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // -----------------------------------------------------------------------
    // drawCogPlot
    // -----------------------------------------------------------------------
    // Draw COG history: orthogonal plot (if enabled) and/or polar plot (if enabled).
    function drawCogPlot(dc) {
        var plotWidth  = m_width / 2;
        var plotHeight = 35;

        // Orthogonal COG plot (currently off by default)
        if (m_bDrawOrthogonalCogPlot) {
            dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            m_CogHistory.drawPlot(10, m_height/2 + 33, plotWidth, plotHeight, dc);
        }

        // Polar COG plot (overlay with thicker black under yellow)
        if (m_bDrawPolarCogPlot) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(4);
            m_CogHistory.drawPolarPlot(dc, m_width, m_height, m_WindDirection);

            dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(2);
            m_CogHistory.drawPolarPlot(dc, m_width, m_height, m_WindDirection);
        }
    }

    // -----------------------------------------------------------------------
    // moveToOrigoC
    // -----------------------------------------------------------------------
    // Move the "pen" to (x, y) in a coordinate system with origin at screen
    // center. Subsequent lineToOrigoC() uses this as the starting point.
    function moveToOrigoC(dc, x, y) {
        prevX = x;
        prevY = y;
    }

    // -----------------------------------------------------------------------
    // lineToOrigoC
    // -----------------------------------------------------------------------
    // Draw a line from the last moveToOrigoC() position to (nextX, nextY)
    // in the same center-origin coordinate system.
    function lineToOrigoC(dc, nextX, nextY) {
        dc.drawLine((m_width/2) + prevX, (m_height/2) + prevY,
                    (m_width/2) + nextX, (m_height/2) + nextY);
        prevX = nextX;
        prevY = nextY;
    }
}
