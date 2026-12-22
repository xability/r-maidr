// Biblioshiny also draws charts directly in HTML, outside the plot widgets.
(function ($) {
  'use strict';
  if (!$) return;

  function bind(element, id, layer, bound) {
    if (!layer.data.length) return;
    layer.id = id + '-layer';
    var figure = { id: id, subplots: [[{ layers: [layer] }]] };
    element.setAttribute('maidr-data', JSON.stringify(figure));
    element.dispatchEvent(new CustomEvent('maidr:bindchart', { bubbles: true, detail: figure }));
    element.removeAttribute('maidr-data');
    bound.push(element);
  }

  // The tooltips carry the exact percentages, even for a zero drawn one pixel high.
  function missingData(output, bound) {
    output.querySelectorAll('tr').forEach(function (row, i) {
      var svg = row.querySelector('svg');
      if (!svg) return;
      var data = [];
      var selectors = [];
      svg.querySelectorAll('rect').forEach(function (bar, index) {
        var title = bar.querySelector('title');
        var match = title && /^(\d+):\s*([\d.,]+)%$/.exec(title.textContent);
        if (!match) return;
        data.push({ x: match[1], y: Number(match[2].replace(',', '.')) });
        selectors.push('rect:nth-of-type(' + (index + 1) + ')');
      });
      bind(svg, 'maidr-missing-' + i, {
        type: 'bar', data: data, selectors: selectors,
        title: row.cells[0].textContent.trim() + ' missing by year',
        axes: { x: { label: 'Year' }, y: { label: 'Missing (%)' } }
      }, bound);
    });
  }

  function authorProfile(output, bound) {
    var card = output.querySelector('.author-bio-card, .local-author-bio-card');
    if (!card) return;
    var author = card.querySelector('.author-header h2');
    function explore(chart, kind, title, layer) {
      if (!layer.data.length) return;
      // A separate tab stop keeps topic links outside the chart's role="img"
      // and leaves the percentage widths of the publication bars intact.
      var target = document.createElement('span');
      target.textContent = 'Explore ' + title + ' with MAIDR';
      chart.before(target);
      layer.title = author ? author.textContent.trim() + ' — ' + title : title;
      bind(target, output.id + '-' + kind, layer, bound);
    }

    // Read the two printed labels on each bar. The local profile gives a
    // zero-count year a nonzero height so that readers can still see it.
    var trend = Array.from(card.querySelectorAll(':scope > h4')).find(function (h) {
      return h.textContent.trim() === 'Publication Trends (Last 10 Years)';
    });
    var chart = trend && trend.nextElementSibling;
    if (chart && chart.firstElementChild) {
      var bars = Array.from(chart.firstElementChild.children);
      var years = [];
      bars.forEach(function (bar) {
        if (bar.children.length !== 2) return;
        var year = bar.children[0].textContent.trim();
        var count = bar.children[1].textContent.trim();
        if (/^\d{4}$/.test(year) && /^\d+$/.test(count)) {
          years.push({ x: year, y: Number(count) });
        }
      });
      if (years.length === bars.length) {
        explore(chart, 'trend', 'publication trends', {
          type: 'bar', data: years,
          axes: { x: { label: 'Year' }, y: { label: 'Publications' } }
        });
      }
    }

    var group = card.querySelector('.topics-container, .keywords-container');
    if (!group) return;
    var topics = group.classList.contains('topics-container');
    var data = [];
    group.querySelectorAll('.topic-badge, .keyword-badge').forEach(function (badge) {
      var match = /^(.+) \((\d+)\)$/.exec(badge.textContent.trim());
      if (match) data.push({ x: match[1], y: Number(match[2]) });
    });
    explore(group, 'terms', topics ? 'research topics' : 'keywords', {
      type: 'word_cloud', data: data,
      axes: { x: { label: topics ? 'Topic' : 'Keyword' }, y: { label: 'Count' } }
    });
  }

  // Observe the output's own children only. Shiny can finish inserting UI
  // asynchronously, and MAIDR's changes inside a card must not rebind it.
  var outputs = new WeakMap();
  $(document).on('shiny:value.maidr shiny:unbound.maidr', function (event) {
    var output = event.target;
    var reader;
    if (output.id === 'missingDataTable') reader = missingData;
    else if (/^Author(?:BioPage|LocalProfile)UI2?$/.test(output.id)) reader = authorProfile;
    else return;

    var current = outputs.get(output);
    if (event.type === 'shiny:unbound') {
      if (current) current();
      outputs.delete(output);
      return;
    }
    if (current) return;
    var bound = [];
    function clear() {
      bound.forEach(function (element) {
        document.dispatchEvent(new CustomEvent('maidr:unbindchart', { detail: element }));
      });
      bound = [];
    }
    var observer = new MutationObserver(function () {
      clear();
      reader(output, bound);
    });
    observer.observe(output, { childList: true });
    outputs.set(output, function () {
      observer.disconnect();
      clear();
    });
  });
})(window.jQuery);
