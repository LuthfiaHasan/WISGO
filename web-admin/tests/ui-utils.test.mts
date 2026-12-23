import test from 'node:test';
import assert from 'node:assert/strict';
import { buildPageNumbers } from '../src/components/ui/TablePagination';
import { markTabItemsSeen } from '../src/utils/tabUnread';

test('TablePagination: buildPageNumbers handles small, middle, start, and end ranges', () => {
  assert.deepEqual(buildPageNumbers(1, 1), [1]);
  assert.deepEqual(buildPageNumbers(2, 5), [1, 2, 3, 4, 5]);
  assert.deepEqual(buildPageNumbers(1, 10), [1, 2, 'ellipsis', 10]);
  assert.deepEqual(buildPageNumbers(5, 10), [1, 'ellipsis', 4, 5, 6, 'ellipsis', 10]);
  assert.deepEqual(buildPageNumbers(10, 10), [1, 'ellipsis', 9, 10]);
});

test('tabUnread: markTabItemsSeen stores seen IDs without duplicates and caps at 300', () => {
  const store = new Map<string, string>();
  const dispatched: string[] = [];
  const prevWindow = (globalThis as Record<string, unknown>).window;

  (globalThis as Record<string, unknown>).window = {
    localStorage: {
      getItem: (k: string) => store.get(k) ?? null,
      setItem: (k: string, v: string) => {
        store.set(k, v);
      },
    },
    dispatchEvent: (ev: { type?: string }) => {
      dispatched.push(ev.type || 'custom');
    },
  };
  const prevCustomEvent = (globalThis as Record<string, unknown>).CustomEvent;
  (globalThis as Record<string, unknown>).CustomEvent = class {
    type: string;
    constructor(type: string) {
      this.type = type;
    }
  };

  try {
    markTabItemsSeen('dest:ugc', ['id-1', 'id-2', 'id-1', '  ']);
    const saved = JSON.parse(store.get('wisgo_admin_tab_seen_ids_v1') || '{}');
    assert.deepEqual(saved['dest:ugc'], ['id-1', 'id-2']);
    assert.equal(dispatched.length, 1);

    // Calling again with identical IDs should not re-dispatch event
    markTabItemsSeen('dest:ugc', ['id-1', 'id-2']);
    assert.equal(dispatched.length, 1);

    // Adding >300 IDs trims oldest entries
    const bulk = Array.from({ length: 320 }, (_, i) => `item-${i}`);
    markTabItemsSeen('dest:bulk', bulk);
    const savedBulk = JSON.parse(store.get('wisgo_admin_tab_seen_ids_v1') || '{}');
    assert.equal(savedBulk['dest:bulk'].length, 300);
    assert.equal(savedBulk['dest:bulk'][0], 'item-20');
  } finally {
    (globalThis as Record<string, unknown>).window = prevWindow;
    (globalThis as Record<string, unknown>).CustomEvent = prevCustomEvent;
  }
});
