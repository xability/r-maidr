// Plotly's built-in reader does not expose its schema. Take over only a
// numeric marker chart for which the R widget supplies extra information.
(function () {
  'use strict';

  const bridge = window.maidrWidgetScatter;
  const bindings = new WeakMap();
  const vector = value => Array.isArray(value) || ArrayBuffer.isView(value);
  const numberAt = (value, i) => {
    const n = vector(value) ? value[i] : value;
    return Number.isFinite(n) ? n : undefined;
  };
  const text = value => typeof value === 'string' && value.trim() ? value.trim() : undefined;
  const title = value => text(value?.text ?? value);

  function axis(el, key) {
    const id = key[0] + 'axis' + key.slice(1);
    const full = el._fullLayout[id];
    if (!full?.domain || !['linear', 'log'].includes(full.type) || full.overlaying) return;
    const config = { label: title(el.layout[id]?.title) };
    // Plotly reports a log range as exponents, while MAIDR bins raw values.
    if (full.type === 'linear' && full.range) {
      const [a, b] = full.range;
      const step = full.tickmode === 'array' ?
        Math.abs(full.tickvals?.[1] - full.tickvals?.[0]) : full.dtick;
      if (Number.isFinite(a) && Number.isFinite(b) && Number.isFinite(step) && step > 0) {
        Object.assign(config, { min: Math.min(a, b), max: Math.max(a, b), tickStep: step });
      }
    }
    return { config, domain: full.domain };
  }

  // plotly and ggplotly can add one or two invisible points just to draw
  // a colour scale. These are neither observations nor a legend group.
  function colourScale(trace) {
    return trace.marker?.colorbar && trace.showlegend === false &&
      (trace.opacity === 0 || trace.marker.opacity === 0) &&
      ['none', 'skip'].includes(trace.hoverinfo) && trace.x?.length <= 2;
  }

  function selector(svg, trace, panel, rows) {
    // WebGL has no SVG marks. A sampled SVG (marker.maxdisplayed) may
    // omit marks too. Never associate a reading with a neighbouring point.
    if (trace.type === 'scattergl' || !trace.uid || !/^[\w-]+$/.test(trace.uid)) return;
    const css = '.subplot.' + panel + ' .scatterlayer g.trace.trace' + trace.uid + ' .points path.point';
    const marks = svg.querySelectorAll(css);
    if (marks.length === rows.length && rows.every((row, i) => marks[i].__data__?.i === row.index)) {
      return css;
    }
  }

  function read(el, svg, scatter) {
    const traces = el._fullData;
    if (!traces?.length || traces.length !== el.data?.length || !el._fullLayout || !el.layout) return;
    const panels = new Map();
    const parts = [];
    const legend = title(el.layout.legend?.title);
    for (const [traceIndex, trace] of traces.entries()) {
      const input = el.data[traceIndex];
      if (!['scatter', 'scattergl'].includes(trace.type)) return;
      if (colourScale(input)) continue;
      const mode = trace.mode ?? input.mode;
      const fill = trace.fill ?? input.fill;
      // Leave the entire figure to core if any layer needs another reader.
      if (!mode?.includes('markers') || mode.includes('lines') ||
          (fill && fill !== 'none') || trace.stackgroup || input.transforms?.length ||
          trace.error_x?.visible || trace.error_y?.visible) return;

      const x = trace.x ?? input.x;
      const y = trace.y ?? input.y;
      if (!vector(x) || !vector(y) || x.length !== y.length) return;
      const xKey = trace.xaxis ?? input.xaxis ?? 'x';
      const yKey = trace.yaxis ?? input.yaxis ?? 'y';
      const panel = xKey + yKey;
      const xAxis = axis(el, xKey);
      const yAxis = axis(el, yKey);
      if (!xAxis || !yAxis) return;

      const rows = [];
      const name = text(input.name);
      const part = {
        traceIndex, name, panel, length: x.length, rows, layer: null,
        groupLabel: legend?.includes('<') ? undefined : legend
      };
      parts.push(part);
      if (trace.visible === false || trace.visible === 'legendonly') continue;

      const data = [];
      const marker = input.marker || {};
      for (let i = 0; i < x.length; i++) {
        if (x[i] == null || y[i] == null) continue;
        if (typeof x[i] !== 'number' || typeof y[i] !== 'number') return;
        if (!Number.isFinite(x[i]) || !Number.isFinite(y[i])) continue;
        const custom = input.customdata?.[i];
        data.push({ x: x[i], y: y[i] });
        rows.push({
          index: i, z: Number.isFinite(custom?.z) ? custom.z : undefined,
          group: text(custom?.zGroup) || text(custom?.z),
          colour: numberAt(marker.color, i), size: numberAt(marker.size, i),
          opacity: numberAt(marker.opacity ?? input.opacity, i)
        });
      }
      if (!data.length) continue;
      part.layer = {
        id: String(traceIndex), type: 'point', name, data,
        axes: { x: xAxis.config, y: yAxis.config },
        selectors: selector(svg, trace, panel, rows)
      };
      if (!panels.has(panel)) {
        panels.set(panel, { panel, left: xAxis.domain[0], top: yAxis.domain[1], layers: [] });
      }
      panels.get(panel).layers.push(part.layer);
    }

    const grid = new Map();
    const id = el.id.replace(/[^\w-]/g, '_');
    const ordered = [...panels.values()].sort((a, b) => b.top - a.top || a.left - b.left);
    for (const { panel, top, layers } of ordered) {
      if (!grid.has(top)) grid.set(top, []);
      const cell = { layers };
      if (panels.size > 1) {
        cell.selector = 'g[id="axes_' + id + '_' + panel + '"]';
        if (layers.length === 1) layers[0].title = layers[0].name;
      }
      grid.get(top).push(cell);
    }
    // null pauses an empty chart, undefined hands an ordinary chart to core.
    if (!grid.size) return null;
    const schema = { id: el.id, title: title(el.layout.title), subplots: [...grid.values()], live: true };
    const result = bridge.enrich(el, schema, parts, scatter);
    if (result !== schema) return result;
  }

  function unbind(el, state) {
    el.removeListener?.('plotly_afterplot', state.redraw);
    if (state.mounted) document.dispatchEvent(new CustomEvent('maidr:unbindchart', { detail: state.svg }));
    bindings.delete(el);
    el.removeAttribute('data-maidr-auto');
  }

  bridge.plotly = function (el, data, bind) {
    // During React adoption the first SVG briefly leaves the div. The next
    // svg.main-svg is Plotly's overlay and must never host a second reader.
    const svg = el._fullLayout?._paper?.node() || el.querySelector('svg.main-svg');
    let state = bindings.get(el);
    if (state && state.svg !== svg) {
      unbind(el, state);
      state = undefined;
    }
    if (!svg || !el.contains(svg) || !el.on || (!state && el.hasAttribute('data-maidr-auto'))) return;

    const schema = read(el, svg, data.scatter);
    if (schema === undefined) {
      if (state) unbind(el, state);
      return;
    }
    if (!state) {
      // Claim the div synchronously, before core's mutation observer runs.
      el.setAttribute('data-maidr-auto', '1');
      state = { svg, redraw: () => bridge.plotly(el, state.data, bind) };
      bindings.set(el, state);
      el.on('plotly_afterplot', state.redraw);
    }
    state.data = data;
    const json = JSON.stringify(schema);
    if (json === state.json) return;
    state.json = json;
    if (!schema) {
      // All traces are hidden. Keep listening for the next legend click.
      if (state.mounted) document.dispatchEvent(new CustomEvent('maidr:unbindchart', { detail: svg }));
    } else if (!state.mounted || !window.maidrLive?.setData(schema)) {
      bind(svg, schema);
    }
    state.mounted = Boolean(schema);
  };
})();
