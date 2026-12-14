import { ref, onBeforeUnmount } from 'vue';

const STORAGE_PREFIX = 'cw_panel_width_';

// Drag-to-resize for a side column. `edge` is the side the handle sits on:
// 'right' grows the panel when dragged right (conversation list), 'left' grows it
// when dragged left (contact panel). The width is remembered per browser.
// Double-clicking the handle resets to the default (null = original CSS width).
export function usePanelResize(key, { min, max, edge = 'right' }) {
  const stored = Number(localStorage.getItem(STORAGE_PREFIX + key));
  const width = ref(stored >= min && stored <= max ? stored : null);
  const isResizing = ref(false);
  let startX = 0;
  let startWidth = 0;

  const onMove = event => {
    const delta = event.clientX - startX;
    const next = startWidth + (edge === 'right' ? delta : -delta);
    width.value = Math.round(Math.min(max, Math.max(min, next)));
  };

  const stop = () => {
    isResizing.value = false;
    document.body.style.cursor = '';
    document.body.style.userSelect = '';
    window.removeEventListener('pointermove', onMove);
    window.removeEventListener('pointerup', stop);
    if (width.value) localStorage.setItem(STORAGE_PREFIX + key, width.value);
  };

  const startResize = (event, panelEl) => {
    event.preventDefault();
    startX = event.clientX;
    startWidth = width.value || panelEl?.getBoundingClientRect().width || min;
    isResizing.value = true;
    document.body.style.cursor = 'col-resize';
    document.body.style.userSelect = 'none';
    window.addEventListener('pointermove', onMove);
    window.addEventListener('pointerup', stop);
  };

  const reset = () => {
    width.value = null;
    localStorage.removeItem(STORAGE_PREFIX + key);
  };

  onBeforeUnmount(stop);

  return { width, isResizing, startResize, reset };
}
