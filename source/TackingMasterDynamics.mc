// ============================================================================
// TackingMasterDynamics.mc  (bata.2 hotfix: empty-ring guards & bounds)
// ----------------------------------------------------------------------------
// Purpose  : Maintain rolling histories (speed/COG) with light smoothing and
//            provide drawing helpers for orthogonal & polar plots.
// Notes    :
//   * DUMMY for "no data": 999.00001
//   * m_NowPointer == m_Size  → ring is empty (sentinel). Do not read.
//   * Added early returns in drawPolarPlot/drawPlot when ring is empty.
//   * Fixed index guards: use >= m_Size (not > m_Size).
// ============================================================================

using Toybox.System as System;
using Toybox.Math;
using Toybox.Graphics;
using Toybox.Lang as Lang;

// Quadrant helper for [0..360)
function Quadrant(degree as Lang.Float) as Lang.Number {
    if      ((degree >=   0) && (degree <  90)) { return 1; }
    else if ((degree >=  90) && (degree < 180)) { return 2; }
    else if ((degree >= 180) && (degree < 270)) { return 3; }
    else if ((degree >= 270) && (degree < 360)) { return 4; }
    return -1;
}

class TackingMasterDynamics {

    // Configuration/state
    var m_Size            as Lang.Number = 10;            // ring length
    var m_aData       as Lang.Array<Lang.Float>;          // raw
    var m_aDataSmooth as Lang.Array<Lang.Float>;          // smoothed
    var m_nSmoothingWith  as Lang.Number = 2;             // 2: weighted, 0: off
    var m_NowPointer      as Lang.Number;                  // head index (or sentinel)

    // Plot scaling
    var m_PlotMaxData     as Lang.Float;
    var m_PlotMinData     as Lang.Float;
    var m_bCOG            as Lang.Boolean;                 // degrees when true

    // Previous "pen" location (per-draw)
    var m_PrevWatchX as Lang.Float or Null;
    var m_PrevWatchY as Lang.Float or Null;

    const DUMMY = 999.00001;

    // Sentinel-aware check: ring has at least one item?
    function ringHasData() as Lang.Boolean {
        return (m_NowPointer >= 0 && m_NowPointer < m_Size);
    }

    function initialize(Size as Lang.Number, bCOG as Lang.Boolean) {
        m_Size = Size;
        m_bCOG = bCOG;
        m_NowPointer = m_Size; // sentinel: empty ring

        m_aData       = [];
        m_aDataSmooth = [];
        for (var i = 0; i < m_Size; i += 1) {
            m_aData.add(DUMMY);
            m_aDataSmooth.add(DUMMY);
        }
        m_PlotMaxData = 2.0;
        m_PlotMinData = 0.0;

        m_PrevWatchX = null;
        m_PrevWatchY = null;
    }

    // Demo filler
    function fillDemData() {
        for (var i = 0; i < m_Size + 3; i += 1) {
            var demodata = Math.PI * 2.0;
            demodata = Math.sin(demodata * i / m_Size) + 2.0;
            me.push(demodata);
        }
    }

    // Insert latest data
    function push(newData as Lang.Float) {
        m_NowPointer += 1;
        if (m_NowPointer >= m_Size) { m_NowPointer = 0; }

        m_aData[m_NowPointer] = newData;

        // prev indices (ring)
        var Prev1Pointer;
        var Prev2Pointer;
        var Prev3Pointer;
        var Prev4Pointer;

        if (m_NowPointer == 0) { Prev1Pointer = m_Size - 1; } else { Prev1Pointer = m_NowPointer - 1; }
        if (Prev1Pointer == 0) { Prev2Pointer = m_Size - 1; } else { Prev2Pointer = Prev1Pointer - 1; }
        if (Prev2Pointer == 0) { Prev3Pointer = m_Size - 1; } else { Prev3Pointer = Prev2Pointer - 1; }
        if (Prev3Pointer == 0) { Prev4Pointer = m_Size - 1; } else { Prev4Pointer = Prev3Pointer - 1; }

        var DataPrev1 = (m_aData[Prev1Pointer] as Lang.Float);
        var DataPrev2 = (m_aData[Prev2Pointer] as Lang.Float);
        var DataPrev3 = (m_aData[Prev3Pointer] as Lang.Float);
        var DataPrev4 = (m_aData[Prev4Pointer] as Lang.Float);

        // fill gaps while warming up
        if (DataPrev1 > 900) { DataPrev1 = newData; }
        if (DataPrev2 > 900) { DataPrev2 = newData; }
        if (DataPrev3 > 900) { DataPrev3 = newData; }
        if (DataPrev4 > 900) { DataPrev4 = newData; }

        // unwrap across 360 for COG cluster Q1/Q4
        var cur = newData;
        if (m_bCOG) {
            var Quad0 = Quadrant(cur);
            var Quad1 = Quadrant(DataPrev1);
            var Quad2 = Quadrant(DataPrev2);
            var Quad3 = Quadrant(DataPrev3);
            var Quad4 = Quadrant(DataPrev4);

            if ((Quad0==1 || Quad0==4) &&
                (Quad1==1 || Quad1==4) &&
                (Quad2==1 || Quad2==4) &&
                (Quad3==1 || Quad3==4) &&
                (Quad4==1 || Quad4==4)) {
                if (Quad0==1) { cur       = cur       + 360.0; }
                if (Quad1==1) { DataPrev1 = DataPrev1 + 360.0; }
                if (Quad2==1) { DataPrev2 = DataPrev2 + 360.0; }
                if (Quad3==1) { DataPrev3 = DataPrev3 + 360.0; }
                if (Quad4==1) { DataPrev4 = DataPrev4 + 360.0; }
            }
        }

        // smoothing
        if (m_nSmoothingWith == 2) {
            var SmootedDataPrev2 = (DataPrev4*1.5 + DataPrev3*2.0 + DataPrev2*3.0 + DataPrev1*2.0 + cur*1.5) / 10.0;
            var SmootedDataPrev1 = (DataPrev2 + DataPrev1*2.0 + cur) / 4.0;

            m_aDataSmooth[Prev2Pointer] = SmootedDataPrev2;
            m_aDataSmooth[Prev1Pointer] = SmootedDataPrev1;
            m_aDataSmooth[m_NowPointer] = cur;
        } else {
            m_aDataSmooth[m_NowPointer] = cur;
        }
    }

    // Raw
    function getData(sinceNow as Lang.Number) as Lang.Float {
        if (sinceNow < 0 || sinceNow >= m_Size) { return DUMMY; }
        if (!ringHasData()) { return DUMMY; }

        var i = m_NowPointer - sinceNow;
        if (i < 0) { i = m_Size + i; }
        if (i < 0 || i >= m_Size) { return DUMMY; }

        return (m_aData[i] as Lang.Float);
    }

    // Smoothed
    function getSmoothedData(sinceNow as Lang.Number) as Lang.Float {
        if (sinceNow < 0 || sinceNow >= m_Size) { return DUMMY; }
        if (!ringHasData()) { return DUMMY; }

        var i = m_NowPointer - sinceNow;
        if (i < 0) { i = m_Size + i; }
        if (i < 0 || i >= m_Size) { return DUMMY; }

        return (m_aDataSmooth[i] as Lang.Float);
    }

    // Min/Max (ignore DUMMY)
    function Min() as Lang.Float {
        var Minimum =  1.0e9;
        for (var i = 0; i < m_aData.size(); i += 1) {
            var v = (m_aData[i] as Lang.Float);
            if (v < 900.0 && v < Minimum) { Minimum = v; }
        }
        if (Minimum == 1.0e9) { Minimum = 0.0; }
        return Minimum;
    }

    function Max() as Lang.Float {
        var Maximum = -1.0e9;
        for (var i = 0; i < m_aData.size(); i += 1) {
            var v = (m_aData[i] as Lang.Float);
            if (v < 900.0 && v > Maximum) { Maximum = v; }
        }
        if (Maximum == -1.0e9) { Maximum = 0.0; }
        return Maximum;
    }

    // Debug
    function Print() {
        System.println("Dynamics::Print() - m_NowPointer=" + me.m_NowPointer );
        for (var i = 0; i < m_aData.size(); i += 1) {
            System.print("Dynamics[" + i + "]=" + m_aData[i] + " ");
            if (i == me.m_NowPointer) { System.println("<-"); }
            else { System.println(" "); }
        }
    }

    function PrintReverse() {
        System.println("Dynamics::PrintReverse()");
        for (var sinceNow = 0; sinceNow < m_Size; sinceNow += 1) {
            var Data = getData(sinceNow);
            System.println("sinceNow=" + sinceNow + " Data=" + Data);
        }
    }

    // Polar plot (wind-relative)
    function drawPolarPlot(dc, width, height, WindDirection) {
        // Early out when ring is empty
        if (!ringHasData()) { return; }

        m_PrevWatchX = null;
        m_PrevWatchY = null;

        for (var sinceNow = 0; sinceNow < m_Size; sinceNow += 1) {
            var dataVal = getSmoothedData(sinceNow);
            if (dataVal < 900) {
                plotPolarCoordToWatchCoord(dc, width, height, WindDirection, dataVal, sinceNow);
            }
        }
    }

    function plotPolarCoordToWatchCoord(dc, width, height, WindDirection, Data, sinceNow) {
        var i = -(WindDirection + 90 - Data)/180.0 * Math.PI;
        var X = ((width  / 2) - 5) * ((m_Size.toFloat() - sinceNow) / m_Size) * Math.cos(i);
        var Y = ((height / 2) - 5) * ((m_Size.toFloat() - sinceNow) / m_Size) * Math.sin(i);
        var WatchX = X + (width / 2);
        var WatchY = Y + (height / 2);

        if (m_PrevWatchX == null) {
            m_PrevWatchX = WatchX;
            m_PrevWatchY = WatchY;
        }
        if (sinceNow == 0) {
            m_PrevWatchX = WatchX;
            m_PrevWatchY = WatchY;
        } else if (sinceNow < m_Size - 1) {
            dc.drawLine(m_PrevWatchX, m_PrevWatchY, WatchX, WatchY);
        }

        m_PrevWatchX = WatchX;
        m_PrevWatchY = WatchY;
    }

    // Orthogonal strip chart
    function drawPlot(DX, DY, width, height, dc) {
        // Early out when ring is empty
        if (!ringHasData()) { return; }

        m_PrevWatchX = null;
        m_PrevWatchY = null;

        var dataMin = me.Min();
        var dataMax = me.Max();

        if (m_PlotMinData < dataMin) {
            m_PlotMinData = m_PlotMinData + 0.05;
        } else {
            m_PlotMinData = dataMin;
        }

        if (m_PlotMaxData > dataMax) {
            m_PlotMaxData = m_PlotMaxData - 0.05;
        } else {
            m_PlotMaxData = dataMax;
        }

        var DisplayAbsicce = (m_PlotMaxData + m_PlotMinData) / 2.0;

        dc.setColor(Graphics.COLOR_DK_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        plotCoordToWatchCoord(dc, DX, DY, width, height, m_PlotMaxData, m_PlotMinData, DisplayAbsicce, 0);
        plotCoordToWatchCoord(dc, DX, DY, width, height, m_PlotMaxData, m_PlotMinData, DisplayAbsicce, m_Size - 2);

        if (DisplayAbsicce + 1 < m_PlotMaxData) {
            plotCoordToWatchCoord(dc, DX, DY, width, height, m_PlotMaxData, m_PlotMinData, DisplayAbsicce + 1, 0);
            plotCoordToWatchCoord(dc, DX, DY, width, height, m_PlotMaxData, m_PlotMinData, DisplayAbsicce + 1, m_Size - 2);
        }
        if (DisplayAbsicce - 1 > m_PlotMinData) {
            plotCoordToWatchCoord(dc, DX, DY, width, height, m_PlotMaxData, m_PlotMinData, DisplayAbsicce - 1, 0);
            plotCoordToWatchCoord(dc, DX, DY, width, height, m_PlotMaxData, m_PlotMinData, DisplayAbsicce - 1, m_Size - 2);
        }

        // back shadow
        dc.setPenWidth(7);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        for (var sinceNow = 0; sinceNow < m_Size - 1; sinceNow += 1) {
            var data1 = getSmoothedData(sinceNow);
            if (data1 < 900) {
                plotCoordToWatchCoord(dc, DX, DY, width, height, m_PlotMaxData, m_PlotMinData, data1, sinceNow);
            }
        }

        // foreground
        dc.setPenWidth(3);
        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        for (var sinceNow2 = 0; sinceNow2 < m_Size; sinceNow2 += 1) {
            var data2 = getSmoothedData(sinceNow2);
            if (data2 < 900) {
                plotCoordToWatchCoord(dc, DX, DY, width, height, m_PlotMaxData, m_PlotMinData, data2, sinceNow2);
            }
        }
    }

    // Data→screen transform (draw segment)
    function plotCoordToWatchCoord(dc, DX, DY, width, height, dataMax, dataMin, data, time) {
        if ((dataMax.toFloat() - dataMin) == 0.0) { return; }

        var WatchX = DX + width - ((time.toFloat() / m_Size.toFloat()) * width.toFloat());
        var WatchY = DY + height * ((dataMax.toFloat() - data) / (dataMax.toFloat() - dataMin));

        if (m_PrevWatchX == null) {
            m_PrevWatchX = WatchX;
            m_PrevWatchY = WatchY;
        }
        if (time == 0) {
            m_PrevWatchX = WatchX;
            m_PrevWatchY = WatchY;
        } else if (time < m_Size - 1) {
            dc.drawLine(m_PrevWatchX, m_PrevWatchY, WatchX, WatchY);
        }

        m_PrevWatchX = WatchX;
        m_PrevWatchY = WatchY;
    }
}
