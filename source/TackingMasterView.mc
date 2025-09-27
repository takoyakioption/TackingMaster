// ============================================================================
// TackingMasterView.mc  (bata.2)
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
//   - COG (m_COG_deg) remains float.
//   - A 1 Hz timer keeps the view fresh for time/position updates.
//   - Low-speed COG stabilization (< 0.3 m/s) prevents jitter.
// ============================================================================

using Toybox.WatchUi;
using Toybox.System as System;
using Toybox.Graphics;
using Toybox.Application as Application;
using Toybox.Timer;
using Toybox.Position;
using Toybox.Math;

// Unit/threshold constants
const MS_TO_KNOT = 1.9438444924406;     // m/s -> knots
const COG_STABLE_SOG_THRESHOLD = 0.3;   // m/s  (freeze COG under this speed)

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
    var m_COG_deg = 0.0;           // float 0..360
    var m_lastStableCOG = 0.0;     // keep last reliable COG for low speed
    var m_Speed_kn = 0.0;          // float knots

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
    // Purpose : One-time setup when this View is instantiated. Create timer and
    //           cache static device settings. Do NOT cache Storage-backed
    //           toggles here; they will be synced in onUpdate().
    // Side fx : Ensures WindDirection exists in Storage (read-with-default).
    function initialize() {
        View.initialize();

        m_timer = new Timer.Timer();
        m_screenShape = System.getDeviceSettings().screenShape;

        // Ensure WindDirection has a sensible initial value in Storage.
        var wd = Application.Storage.getValue("WindDirection");
        if (wd == null) {
            wd = 100; // app default
            Application.Storage.setValue("WindDirection", wd);
        }

        // Safe initial defaults; real values are synced in onUpdate().
        m_bDrawBoat              = true;
        m_bDrawNWSE              = true;
        m_bDrawSpeedPlot         = true;
        m_bDrawPolarCogPlot      = true;
        m_bDrawOrthogonalCogPlot = false;
    }

    // -----------------------------------------------------------------------
    // onLayout
    // -----------------------------------------------------------------------
    // Purpose : Load layout resources. Called when the view’s layout is set up.
    function onLayout(dc) {
        setLayout(Rez.Layouts.MainLayout(dc));
    }

    // -----------------------------------------------------------------------
    // onTimer
    // -----------------------------------------------------------------------
    // Purpose : Timer callback fired once per second to request a redraw so
    //           that live data keeps updating even without user interaction.
    function onTimer() as Void {
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // onShow
    // -----------------------------------------------------------------------
    // Purpose : Called when the View is brought to the foreground.
    // Side fx : Start the timer and force an initial update.
    function onShow() {
        m_timer.stop();
        m_timer.start(method(:onTimer), 1000, true); // 1 Hz refresh
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // setPosition
    // -----------------------------------------------------------------------
    // Purpose : Accept latest Position.Info pushed from controller and request redraw.
    function setPosition(info) {
        m_posnInfo = info;
        WatchUi.requestUpdate();
    }

    // -----------------------------------------------------------------------
    // syncStateFromStorage
    // -----------------------------------------------------------------------
    // Purpose : Pull the latest values from Application.Storage and derive
    //           wind-related angles. Called at the start of onUpdate().
    function syncStateFromStorage() {
        // WindDirection (default 100 deg, persist default if missing)
        var wd = Application.Storage.getValue("WindDirection");
        if (wd == null) {
            wd = 100;
            Application.Storage.setValue("WindDirection", wd);
        }

        // Force integer (Long) for wind direction and laylines
        m_WindDirection = normalize360i(wd.toFloat());

        var tackHalf = Math.round(m_TackAngle / 2).toLong(); // e.g., 45
        m_WindDirStarboard = normalize360i((m_WindDirection + tackHalf).toFloat());
        m_WindDirPort      = normalize360i((m_WindDirection - tackHalf).toFloat());

        // Visibility toggles: read-with-default then persist (no Nulls)
        var v;

        v = Application.Storage.getValue("DrawBoat");
        if (v == null) { v = true;  Application.Storage.setValue("DrawBoat", v); }
        m_bDrawBoat = (v != false);

        v = Application.Storage.getValue("DrawNWSE");
        if (v == null) { v = false; Application.Storage.setValue("DrawNWSE", v); }
        m_bDrawNWSE = (v != false);

        v = Application.Storage.getValue("DrawSpeedPlot");
        if (v == null) { v = true;  Application.Storage.setValue("DrawSpeedPlot", v); }
        m_bDrawSpeedPlot = (v != false);

        v = Application.Storage.getValue("DrawPolarCogPlot");
        if (v == null) { v = false; Application.Storage.setValue("DrawPolarCogPlot", v); }
        m_bDrawPolarCogPlot = (v != false);

        // Orthogonal plot is currently a fixed feature toggle in code
        m_bDrawOrthogonalCogPlot = false;
    }

    // -----------------------------------------------------------------------
    // onUpdate
    // -----------------------------------------------------------------------
    // Purpose : Main drawing routine. Steps:
    // 1) Let the base class render layout.
    // 2) Sync state from Storage (wind & toggles) for immediate reflection.
    // 3) Read latest COG/SOG from last Position.Info (with low-speed guard).
    // 4) Draw UI layers (ticks, cardinal letters, boat, laylines, plots, data).
    function onUpdate(dc) {
        m_width  = dc.getWidth();
        m_height = dc.getHeight();

        // Draw base layout first.
        View.onUpdate(dc);

        // Always read the latest wind & toggles from Storage.
        syncStateFromStorage();

        // Compute COG and SOG with null/low-speed guards.
        var headingRad = (m_posnInfo != null) ? m_posnInfo.heading : null;
        var speedMs    = (m_posnInfo != null) ? m_posnInfo.speed   : null;
        var hasHeading = (headingRad != null);
        var hasSpeed   = (speedMs != null);

        m_Speed_kn = hasSpeed ? (speedMs * MS_TO_KNOT) : 0.0;

        if (hasHeading && hasSpeed && speedMs >= COG_STABLE_SOG_THRESHOLD) {
            // Normal update
            m_COG_deg = normalize360f(headingRad / Math.PI * 180.0);
            m_lastStableCOG = m_COG_deg;
        } else {
            // Low speed / Null: keep last stable COG
            m_COG_deg = m_lastStableCOG;
        }

        // Update histories
        if (m_Speed_kn >= 0.0 && m_Speed_kn < 99.9) {
            m_SpeedHistory.push(m_Speed_kn);
        }
        if (hasSpeed && speedMs >= COG_STABLE_SOG_THRESHOLD) {
            m_CogHistory.push(m_COG_deg);
        }

        // --- Drawing sequence ---------------------------------------------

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
    // Purpose : Called when the view is removed from the screen. Stop timers.
    function onHide() {
        m_timer.stop();
    }

    // -----------------------------------------------------------------------
    // drawHashMarks
    // -----------------------------------------------------------------------
    // Purpose : Draw tick marks around screen edges (round vs rectangular).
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
    // Purpose : Draw cardinal letters (N/E/S/W) around the circumference
    //           relative to the current wind direction (if enabled).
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
    // Purpose : Draw a dot on the circumference representing current COG
    //           relative to wind-aligned screen coordinates.
    function drawCogDot(dc) {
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
    // Purpose : Draw a boat silhouette rotated to wind-relative COG.
    //           Skips drawing if the DrawBoat toggle is off.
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
    // Purpose : Draw speed history plot when enabled; otherwise draw SOG text.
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
    // Purpose : Draw COG history: orthogonal plot (if enabled) and/or polar plot (if enabled).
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
    // Purpose : Move the "pen" to (x, y) in a coordinate system with origin at screen
    //           center. Subsequent lineToOrigoC() uses this as the starting point.
    function moveToOrigoC(dc, x, y) {
        prevX = x;
        prevY = y;
    }

    // -----------------------------------------------------------------------
    // lineToOrigoC
    // -----------------------------------------------------------------------
    // Purpose : Draw a line from the last moveToOrigoC() position to (nextX, nextY)
    //           in the same center-origin coordinate system.
    function lineToOrigoC(dc, nextX, nextY) {
        dc.drawLine((m_width/2) + prevX, (m_height/2) + prevY,
                    (m_width/2) + nextX, (m_height/2) + nextY);
        prevX = nextX;
        prevY = nextY;
    }
}
