// Missing-data trends are inline SVG in a reactive table. The tooltips
// carry the exact percentages, even for a zero drawn one pixel high.
(function ($) {
  'use strict';
  if (!$) return;
  var bound = new Set();
  $(document).on('shiny:value.maidr', function (event) {
    if (event.name !== 'missingDataTable') return;
    window.requestAnimationFrame(function () {
      bound.forEach(function (svg) {
        if (svg.isConnected) return;
        document.dispatchEvent(new CustomEvent('maidr:unbindchart', { detail: svg }));
        bound.delete(svg);
      });
      document.querySelectorAll('#missingDataTable tr').forEach(function (row, i) {
        var svg = row.querySelector('svg');
        if (!svg || bound.has(svg)) return;
        var data = [];
        var selectors = [];
        svg.querySelectorAll('rect').forEach(function (bar, index) {
          var title = bar.querySelector('title');
          var match = title && /^(\d+):\s*([\d.,]+)%$/.exec(title.textContent);
          if (!match) return;
          data.push({ x: match[1], y: Number(match[2].replace(',', '.')) });
          selectors.push('rect:nth-of-type(' + (index + 1) + ')');
        });
        if (!data.length) return;
        var id = 'maidr-missing-' + i;
        var layer = {
          id: id + '-bars', type: 'bar', data: data, selectors: selectors,
          title: row.cells[0].textContent.trim() + ' missing by year',
          axes: { x: { label: 'Year' }, y: { label: 'Missing (%)' } }
        };
        var figure = { id: id, subplots: [[{ layers: [layer] }]] };
        svg.setAttribute('maidr-data', JSON.stringify(figure));
        svg.dispatchEvent(new CustomEvent('maidr:bindchart', { bubbles: true, detail: figure }));
        svg.removeAttribute('maidr-data');
        bound.add(svg);
      });
    });
  });
})(window.jQuery);
