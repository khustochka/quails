// Species progress chart: cumulative species count per year, overlaid on a common Jan–Dec axis.
// Series data arrive sparse ([[month, day], count] at each change) and are expanded to daily
// values through Dec 31 (or the server's today, for the current year) so the hover crosshair
// shows every year's count on any date.
import * as echarts from 'echarts/core';
import { LineChart } from 'echarts/charts';
import { GridComponent, TooltipComponent, LegendComponent } from 'echarts/components';
import { CanvasRenderer } from 'echarts/renderers';

echarts.use([LineChart, GridComponent, TooltipComponent, LegendComponent, CanvasRenderer]);

const DAY_MS = 24 * 60 * 60 * 1000;
const BASE_YEAR = 2000; // leap year, so Feb 29 has a slot

function dayTimestamp(month, day) {
  return Date.UTC(BASE_YEAR, month - 1, day);
}

// `today` is [year, month, day].
function lastDay(year, today) {
  if (year < today[0]) return dayTimestamp(12, 31);
  return dayTimestamp(today[1], today[2]);
}

// Daily [timestamp, count] pairs from Jan 1 to `end`.
function expandDaily(points, end) {
  if (points.length === 0) return [];
  const result = [];
  let idx = 0;
  let count = 0;
  for (let t = dayTimestamp(1, 1); t <= end; t += DAY_MS) {
    while (idx < points.length && dayTimestamp(...points[idx][0]) <= t) {
      count = parseInt(points[idx][1]);
      idx++;
    }
    result.push([t, count]);
  }
  return result;
}

// Distinct colour per year: hues spread evenly from red (oldest) to violet (newest).
function yearColor(index, total) {
  const hue = total > 1 ? Math.round((index / (total - 1)) * 280) : 220;
  return `hsl(${hue}, 70%, 45%)`;
}

const dateFormat = new Intl.DateTimeFormat('en', { month: 'short', day: 'numeric', timeZone: 'UTC' });

document.addEventListener('DOMContentLoaded', function () {
  const container = document.querySelector('[data-species-progress-chart]');
  if (!container) return;

  const data = JSON.parse(container.dataset.series);
  const today = container.dataset.today.split('-').map(Number);
  const years = Object.keys(data).sort();

  const chart = echarts.init(container);
  chart.setOption({
    tooltip: {
      trigger: 'axis',
      axisPointer: { type: 'line', snap: true },
      formatter(params) {
        if (params.length === 0) return '';
        const max = Math.max(...params.map((p) => p.value[1]));
        const rows = params.map((p) => {
          const row = `${p.marker} ${p.seriesName}: <b>${p.value[1]}</b>`;
          return p.value[1] === max
            ? `<div style="background: #fff3c4; margin: 0 -4px; padding: 0 4px; border-radius: 3px">${row}</div>`
            : `<div>${row}</div>`;
        });
        return dateFormat.format(params[0].value[0]) + rows.join('');
      }
    },
    legend: { top: 0 },
    grid: { left: 8, right: 16, top: 40, bottom: 8 },
    xAxis: {
      type: 'time',
      min: dayTimestamp(1, 1),
      max: dayTimestamp(12, 31),
      axisLabel: { formatter: (value) => dateFormat.format(value), hideOverlap: true }
    },
    yAxis: { type: 'value', name: 'Species' },
    color: years.map((_, i) => yearColor(i, years.length)),
    series: years.map((year) => ({
      name: year,
      type: 'line',
      step: 'end',
      showSymbol: false,
      lineStyle: { width: 1.5 },
      data: expandDaily(data[year], lastDay(parseInt(year), today))
    }))
  });

  window.addEventListener('resize', () => chart.resize());
});
