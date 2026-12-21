// The native adapters know which rows survived the drawing. Attach the
// measurement at that row's source index, including for coincident points.
(function () {
  'use strict';

  const bridge = window.maidrWidgetScatter = window.maidrWidgetScatter || {};
  const finite = Number.isFinite;
  const category = value => {
    // hcaes(group = cyl) retains numeric group codes as series names.
    if (finite(value)) return String(value);
    if (typeof value !== 'string') return;
    const name = value.trim();
    if (name && !/^(?:#[a-f0-9]{3,8}|(?:rgb|hsl)a?\(.*\))$/i.test(name)) return name;
  };

  // The combined selector enumerates marks in document order. That can
  // differ from legend order (e.g. ECharts z-order). If the renderer has no
  // individually identifiable marks, preserve audio without a false outline.
  function joinMarks(el, layers) {
    const data = layers.flatMap(layer => layer.data);
    if (layers.length === 1) return { data, selectors: layers[0].selectors };
    const byMark = new Map();
    const selectors = [];
    for (const layer of layers) {
      if (typeof layer.selectors !== 'string' || !layer.selectors) return { data };
      const selector = layer.selectors + ':not([data-maidr-owned])';
      const marks = el.querySelectorAll(selector);
      if (marks.length !== layer.data.length) return { data };
      marks.forEach((mark, index) => byMark.set(mark, layer.data[index]));
      selectors.push(selector);
    }
    if (byMark.size !== data.length) return { data };
    const union = selectors.join(', ');
    return { selectors: union, data: Array.from(el.querySelectorAll(union), m => byMark.get(m)) };
  }

  function measurement(parts, rows, mapped) {
    if (mapped || rows.some(row => finite(row.z))) {
      return ['z', parts.find(p => p.zLabel)?.zLabel || 'Z'];
    }
    // Style values are relative. Pick one channel for the entire cloud so
    // a missing measurement cannot turn into a radius or an opacity.
    for (const [key, label] of [['colour', 'Colour'], ['size', 'Point size'], ['opacity', 'Opacity']]) {
      const first = rows.find(row => finite(row[key]));
      if (first && rows.some(row => finite(row[key]) && row[key] !== first[key])) {
        return [key, label];
      }
    }
    return [];
  }

  function combine(el, parts, all, settings) {
    const keys = all.map(p => category(p.name));
    const bySeries = keys.length > 1 && keys.every(Boolean) && new Set(keys).size === keys.length;
    const slots = parts.map(p => settings.traces?.[p.traceIndex] || settings);
    const zMapped = slots.some(slot => Array.isArray(slot.z));
    const groupMapped = slots.some(slot => Array.isArray(slot.group));
    const rows = parts.flatMap((p, j) => p.rows.map(row => ({
      ...row,
      z: zMapped ? slots[j].z?.[row.index] : row.z,
      group: category(groupMapped ? slots[j].group?.[row.index] : row.group)
    })));
    const [channel, label] = measurement(parts, rows, zMapped);
    const useNames = bySeries && !groupMapped && parts.every(p => p.rows.every(
      row => !category(row.group) || category(row.group) === category(p.name)
    ));
    const levels = new Set((settings.levels || []).map(category).filter(Boolean));
    if (useNames) {
      keys.forEach(name => levels.add(name));
    } else if (groupMapped) {
      // Hiding the first trace must not give its instrument to the second.
      for (const part of all) {
        const slot = settings.traces?.[part.traceIndex] || settings;
        for (const value of slot.group || []) {
          const name = category(value);
          if (name) levels.add(name);
        }
      }
    } else {
      rows.forEach(row => { if (row.group) levels.add(row.group); });
    }
    if (!channel && !levels.size) return;

    let index = 0;
    const layers = parts.map(part => ({
      ...part.layer,
      data: part.layer.data.map(original => {
        const row = rows[index++];
        const point = { ...original };
        if (channel || row.group) delete point.z;
        if (channel && finite(row[channel])) point.z = row[channel];
        const group = useNames ? category(part.name) : row.group;
        if (group) point.zGroup = group;
        return point;
      })
    }));
    const result = { ...layers[0], ...joinMarks(el, layers), axes: { ...layers[0].axes } };
    if (finite(result.name)) result.name = String(result.name);
    if (channel && result.data.some(p => finite(p.z))) {
      result.axes.z = { label: settings.zLabel || label };
    }
    if (levels.size) {
      const groupLabel = settings.groupLabel || parts.find(p => p.groupLabel)?.groupLabel;
      result.scatterGroups = { label: groupLabel, levels: [...levels] };
      // The reader creates category views from this one source layer. Their
      // indices, scales and instruments remain those of the complete cloud.
      if (levels.size > 1) {
        result.name = 'All';
        if (parts[0].fallbackY && bySeries) delete result.axes.y;
      }
    }
    return result;
  }

  // Retain every other layer, panel and non-scatter adapter decision.
  // A reference unchanged here lets Plotly defer entirely to auto-detection.
  bridge.enrich = function (el, schema, parts, settings = {}) {
    if (!parts.length) return schema;
    const sources = new Map();
    const panels = new Map();
    for (const p of parts) {
      if (!panels.has(p.panel)) panels.set(p.panel, []);
      panels.get(p.panel).push(p);
      if (!p.layer) continue;
      if (p.rows.length !== p.layer.data.length) return schema;
      const slot = settings.traces?.[p.traceIndex] || settings;
      for (const values of [slot.z, slot.group]) {
        if (!Array.isArray(values)) continue;
        if (values.length !== p.length || (!settings.traces && parts.length !== 1)) {
          console.warn('maidr: scatter values do not match the source rows. Keeping the original chart.');
          return schema;
        }
      }
      sources.set(p.layer, p);
    }

    let changed = false;
    const subplots = schema.subplots.map(row => row.map(panel => {
      const replacements = new Map();
      for (const layer of panel.layers) {
        const part = sources.get(layer);
        if (!part || replacements.has(layer)) continue;
        const all = panels.get(part.panel);
        const names = all.map(p => category(p.name));
        // An unnamed trace may represent a separate analysis. Keep it
        // independent, along with traces on another axis or in another panel.
        const grouped = names.every(Boolean) && new Set(names).size === names.length;
        const siblings = grouped ? all.filter(p => panel.layers.includes(p.layer)) : [part];
        const cloud = combine(el, siblings, grouped ? all : [part], settings);
        if (!cloud) continue;
        for (const p of siblings) replacements.set(p.layer, null);
        replacements.set(layer, cloud);
      }
      if (!replacements.size) return panel;
      changed = true;
      const layers = panel.layers.map(l => replacements.has(l) ? replacements.get(l) : l).filter(Boolean);
      const result = { ...panel, layers };
      if (panel.legend) result.legend = layers.map(l => l.name ?? ('Series ' + l.id));
      return result;
    }));
    return changed ? { ...schema, subplots } : schema;
  };
})();
