// Executed in the generated page by verify_browser.py.
(() => {
  const byId = id => document.getElementById(id);
  const assert = (condition, detail) => {
    if (!condition) throw new Error(detail);
  };
  const filter = value => {
    byId('filter').value = value;
    byId('filter').dispatchEvent(new Event('input'));
  };
  const press = key => {
    const event = new KeyboardEvent('keydown', { key, cancelable: true, bubbles: true });
    document.activeElement.dispatchEvent(event);
    return event.defaultPrevented;
  };
  try {
    const dialog = byId('viewer');
    assert(!window.injected, 'Source markup was executed');
    assert(document.documentElement.scrollWidth <= innerWidth, 'Page exceeds viewport');
    assert(document.querySelectorAll('template').length === 1, 'Duplicate source file');
    assert(press('/') && document.activeElement === byId('filter'), 'Search shortcut');
    filter('parse');
    press('Enter');
    assert(!dialog.open, 'Ambiguous matches should not open');
    filter('query input');
    assert(byId('count').textContent === '1 of 4 definitions', 'Scope and signature search');
    assert(press('Enter') && dialog.open, 'Open unique definition and consume Enter');
    assert(byId('symbol').textContent === 'parse', 'Wrong dialog title');
    const highlighted = () => document.querySelector('#code .hit')?.dataset.n;
    assert(highlighted() === '120', 'Missing line from search pattern');
    assert(byId('path').textContent === 'example.c:120', 'Wrong source label');
    byId('later').click();
    assert(!highlighted() && byId('later').disabled, 'End of source');
    byId('definition').click();
    assert(highlighted() === '120', 'Return to the definition');
    byId('earlier').click();
    assert(byId('code').textContent.includes('</template><script>'), 'Source escaping');
    dialog.close();
    assert(document.activeElement === byId('filter'), 'Return search focus');
    assert(press('Escape') && byId('filter').value === '', 'Clear the search');
    byId('kind').value = 'variable';
    byId('kind').dispatchEvent(new Event('change'));
    assert(byId('count').textContent === '2 of 4 definitions', 'Filter by kind');
    for (const [name, warning] of [['stale', 'Line outside'], ['ambiguous', 'No line']]) {
      filter(name);
      document.querySelector('tr:not([hidden]) .code').click();
      assert(!highlighted() && byId('definition').disabled, 'Unexpected target for ' + name);
      assert(byId('range').textContent.includes(warning), 'Missing warning for ' + name);
      dialog.close();
    }
    filter('missing');
    assert(!byId('none').hidden, 'Missing empty state');
    byId('reset').click();
    assert(byId('none').hidden && byId('kind').value === '' && byId('reset').disabled, 'Reset');
    assert(byId('count').textContent === '4 of 4 definitions', 'Lost rows after reset');
    assert(!window.injected, 'Source text became live markup');
    document.body.dataset.result = 'pass';
  } catch (error) {
    document.body.dataset.result = String(error);
  }
})();
