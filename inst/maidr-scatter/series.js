// Match a rendered widget's source rows to the adapter's point layers. Keep
// the adapters' axes, mark selectors and order, including on mixed charts.
(function () {
  'use strict';

  const bridge = window.maidrWidgetScatter = window.maidrWidgetScatter || {};
  const number = value => Number.isFinite(value) ? value : undefined;
  const text = value => typeof value === 'string' && value.trim() ? value.trim() : undefined;
  const internal = opts => opts.isInternal || opts.className?.includes('highcharts-navigator-series');

  function points(schema) {
    return schema.subplots.flatMap(row => row.flatMap(panel =>
      panel.layers.filter(layer => layer.type === 'point')));
  }

  function matches(layer, i, x, y) {
    const point = layer.data[i];
    return point && point.x === x && point.y === y;
  }

  bridge.highcharts = function (el, chart, schema, scatter) {
    const layers = new Map(points(schema).map(layer => [layer.id, layer]));
    const parts = [];
    for (const series of chart.series) {
      const opts = series.options;
      const type = series.type || opts.type || chart.options.chart?.type;
      if (type !== 'scatter' && type !== 'bubble') continue;
      if (internal(opts)) continue;
      // A categorical X scatter becomes a dot plot in the Highcharts adapter.
      if (type === 'scatter' && (series.xAxis?.categories?.length || series.xAxis?.names?.length)) continue;
      const layer = layers.get(String(series.index)) || null;
      if (series.visible && !layer) continue;
      const rows = [];
      const part = {
        layer, rows, name: opts.name, traceIndex: series.index,
        panel: (series.xAxis?.index ?? 0) + ':' + (series.yAxis?.index ?? 0),
        length: opts.data?.length ?? series.data.length
      };
      parts.push(part);
      if (!layer) continue;

      // Match exactly the adapter's null-Y filter, keeping the source index
      // for explicit vectors. Data arrays can have holes after cropping.
      for (let i = 0; i < series.data.length; i++) {
        const point = series.data[i];
        if (!point || point.y === null) continue;
        const x = point.x instanceof Date ? point.x.getTime() : point.x;
        if (!matches(layer, rows.length, x, point.y)) return schema;
        const p = point.options || {};
        // highcharter stores the original colour mapping beside the paint.
        // It also copies unrelated data columns, so avoid guessing from them.
        const colour = p.color != null ? p.colorv : undefined;
        const z = point.z ?? p.z;
        const group = text(p.zGroup) || text(z) || text(colour);
        if (type === 'bubble' && Number.isFinite(z) && p.size === z) part.zLabel = 'Point size';
        if (group && group === text(colour)) part.groupLabel = 'Colour';
        rows.push({
          index: point.index ?? i, z: number(z), group, colour: number(colour),
          size: number(p.marker?.radius) ?? number(opts.marker?.radius),
          opacity: number(p.marker?.fillOpacity) ?? number(p.alpha) ??
            number(p.opacity) ?? number(opts.marker?.fillOpacity) ?? number(opts.opacity)
        });
      }
      if (rows.length !== layer.data.length) return schema;
    }
    return bridge.enrich(el, schema, parts, scatter);
  };

  // When there are several extra dimensions, only a visualMap can identify
  // the one driving a colour scale. Never derive categories from CSS colours.
  function mappedColour(model, series, data, other) {
    const dimensions = new Set();
    model.eachComponent?.({ mainType: 'visualMap' }, map => {
      if (!map.isTargetSeries?.(series) || !map.get('inRange')?.color) return;
      const index = map.getDataDimensionIndex?.(data);
      if (index === undefined) return;
      const dim = data.getDimension?.(index);
      if (other.includes(dim)) dimensions.add(dim);
    });
    return dimensions.size === 1 ? [...dimensions][0] : undefined;
  }

  function echartRows(part, series, model) {
    const data = series.getData();
    const xDim = data.mapDimension?.('x') || data.dimensions[0];
    const yDim = data.mapDimension?.('y') || data.dimensions[1];
    const other = data.dimensions.filter(dim => dim !== xDim && dim !== yDim);
    // e_scatter(x, y, size) carries [x, y, raw size, scaled diameter].
    // The diameter can have a different scale in each grouped R series.
    const sized = other.length === 2 && !series.get('encode') &&
      typeof series.get('symbolSize') === 'function' &&
      other[0] === 'value' && other[1] === 'value0';
    const dim = sized || other.length === 1 ? other[0] : undefined;
    const colourDim = other.length > 1 ? mappedColour(model, series, data, other) : undefined;
    const info = dim === undefined ? undefined : data.getDimensionInfo?.(dim);
    const label = text(info?.displayName);
    const { layer, rows } = part;
    for (let i = 0; i < data.count(); i++) {
      const x = data.get(xDim, i);
      const y = data.get(yDim, i);
      if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
      if (!matches(layer, rows.length, x, y)) return false;
      const item = data.getRawDataItem?.(i);
      const value = dim === undefined ? undefined : data.get(dim, i);
      const category = info?.ordinalMeta?.categories?.[value] ?? value;
      const colour = colourDim === undefined ? undefined : data.get(colourDim, i);
      const group = text(item?.zGroup) || text(item?.z) || text(category) || text(colour);
      const z = number(item?.z) ?? number(category);
      if (group && group === category && label) part.groupLabel = label;
      if (group && group === colour) part.groupLabel =
        text(data.getDimensionInfo?.(colourDim)?.displayName) || 'Colour';
      if (z !== undefined && z === value) part.zLabel = sized ? 'Point size' : label;
      const size = data.getItemVisual?.(i, 'symbolSize');
      rows.push({
        index: data.getRawIndex?.(i) ?? i, z, group, colour: number(colour),
        size: number(Array.isArray(size) && size[0] === size[1] ? size[0] : size),
        opacity: number(data.getItemVisual?.(i, 'style')?.opacity)
      });
    }
    return rows.length === layer.data.length;
  }

  bridge.echarts = function (el, instance, schema, scatter) {
    // ECharts assigns generated layer IDs. The adapter uses eachSeries order
    // for layers, but sorts selectors by paint order and drops hidden series.
    const model = instance.getModel();
    const layers = points(schema);
    const active = new Map();
    const isScatter = series => series.subType === 'scatter' &&
      !(series.get('silent') === true && series.get('symbolSize') === 0);
    model.eachSeries(series => {
      if (isScatter(series)) active.set(series, layers[active.size]);
    });
    if (active.size !== layers.length) return schema;
    const all = [];
    if (model.eachRawSeries) model.eachRawSeries(series => all.push(series));
    else all.push(...active.keys());
    const parts = [];
    for (const series of all) {
      if (!isScatter(series)) continue;
      const layer = active.get(series) || null;
      const axes = series.coordinateSystem;
      if (axes && axes.type !== 'cartesian2d') continue;
      const x = axes?.getAxis('x')?.model;
      const y = axes?.getAxis('y')?.model;
      const part = {
        layer, rows: [], name: series.get('name'), traceIndex: series.seriesIndex,
        panel: (x?.componentIndex ?? series.get('xAxisIndex') ?? 0) + ':' +
          (y?.componentIndex ?? series.get('yAxisIndex') ?? 0),
        length: (series.getRawData?.() || series.getData()).count(),
        fallbackY: !y?.get('name') && !!layer?.name && layer.axes?.y?.label === layer.name
      };
      if (layer && !echartRows(part, series, model)) return schema;
      parts.push(part);
    }
    return bridge.enrich(el, schema, parts, scatter);
  };

  // Observe only widgets with point layers. ECharts finishes removing marks
  // after the legend event. Highcharts marks data changes before its redraw
  // and clears the dirty flag before listeners can read the updated points.
  const followers = new WeakMap();
  bridge.follow = function (el, source, adapter, refresh) {
    followers.get(el)?.();
    let previous;
    let dirty = false;
    function check() {
      const visible = [];
      if (adapter === 'echarts') {
        source.getModel().eachSeries(series => visible.push(series.seriesIndex));
      } else {
        for (const series of source.series) {
          if (series.visible && !internal(series.options)) visible.push(series.index);
        }
      }
      const key = visible.join(',');
      const changed = previous !== undefined && (dirty || key !== previous);
      previous = key;
      dirty = false;
      if (changed) refresh(visible.length > 0);
    }
    check();
    if (adapter === 'echarts') {
      source.on('finished', check);
      followers.set(el, () => {
        if (!source.isDisposed?.()) source.off('finished', check);
      });
    } else if (window.Highcharts?.addEvent) {
      const before = window.Highcharts.addEvent(source, 'beforeRedraw', () => {
        dirty = source.series.some(series => series.visible && series.isDirtyData);
      });
      const after = window.Highcharts.addEvent(source, 'redraw', check);
      followers.set(el, () => { before(); after(); });
    }
  };
})();
