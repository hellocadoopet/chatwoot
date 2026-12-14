<script setup>
// Thin vertical grab bar on a column edge. Drag to resize, double-click to reset.
defineProps({
  edge: { type: String, default: 'right' },
  active: { type: Boolean, default: false },
});
defineEmits(['start', 'reset']);
</script>

<template>
  <div
    role="separator"
    aria-orientation="vertical"
    :title="$t('PANEL_RESIZE.HINT')"
    class="absolute top-0 bottom-0 z-20 hidden w-2 -translate-x-1/2 md:block cursor-col-resize group"
    :class="
      edge === 'right' ? 'ltr:left-full rtl:left-0' : 'ltr:left-0 rtl:left-full'
    "
    @pointerdown="$emit('start', $event)"
    @dblclick="$emit('reset')"
  >
    <div
      class="w-0.5 h-full mx-auto transition-colors"
      :class="
        active ? 'bg-n-brand' : 'bg-transparent group-hover:bg-n-brand/60'
      "
    />
  </div>
</template>
