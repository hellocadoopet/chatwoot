<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import WhatsappBroadcastsAPI from 'dashboard/api/whatsappBroadcasts';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import BroadcastForm from './WhatsAppBroadcastForm.vue';

const { t } = useI18n();
const store = useStore();
const inboxes = useMapGetter('inboxes/getInboxes');

const broadcasts = ref([]);
const isLoading = ref(true);
const editing = ref(null); // null = list, {} = new, broadcast = edit
const busyId = ref(null);

const qrInboxes = computed(() =>
  inboxes.value.filter(
    inbox =>
      inbox.channel_type === 'Channel::Whatsapp' && inbox.provider === 'baileys'
  )
);

const fetchList = async () => {
  try {
    const { data } = await WhatsappBroadcastsAPI.get();
    broadcasts.value = data.payload;
  } finally {
    isLoading.value = false;
  }
};

// Progress moves on its own while a broadcast runs, so refresh every 20s.
let timer;
onMounted(() => {
  store.dispatch('labels/get');
  fetchList();
  timer = setInterval(() => {
    if (!editing.value) fetchList();
  }, 20000);
});
onUnmounted(() => clearInterval(timer));

const errorText = error =>
  error?.response?.data?.error ||
  error?.response?.data?.message ||
  t('WA_BROADCAST.ERROR');

const act = async (broadcast, action) => {
  if (
    action === 'start' &&
    // eslint-disable-next-line no-alert
    !window.confirm(t('WA_BROADCAST.CONFIRM_START', { name: broadcast.name }))
  )
    return;
  if (
    action === 'delete' &&
    // eslint-disable-next-line no-alert
    !window.confirm(t('WA_BROADCAST.CONFIRM_DELETE', { name: broadcast.name }))
  )
    return;
  busyId.value = broadcast.id;
  try {
    if (action === 'delete') await WhatsappBroadcastsAPI.delete(broadcast.id);
    else await WhatsappBroadcastsAPI[action](broadcast.id);
    await fetchList();
  } catch (error) {
    useAlert(errorText(error));
  } finally {
    busyId.value = null;
  }
};

const onSaved = () => {
  editing.value = null;
  fetchList();
};

const STATUS_CLASS = {
  draft: 'bg-n-slate-3 text-n-slate-11',
  running: 'bg-n-teal-3 text-n-teal-11',
  paused: 'bg-n-amber-3 text-n-amber-11',
  completed: 'bg-n-blue-3 text-n-blue-11',
};
const progress = b =>
  b.total_count
    ? Math.round(((b.total_count - b.pending_count) / b.total_count) * 100)
    : 0;
</script>

<template>
  <section class="flex flex-col w-full h-full overflow-y-auto bg-n-surface-1">
    <header class="flex items-start justify-between gap-4 px-6 pt-6 pb-4">
      <div class="flex flex-col gap-1">
        <h1 class="text-xl font-medium text-n-slate-12">
          {{ t('WA_BROADCAST.HEADER') }}
        </h1>
        <p class="max-w-2xl text-sm text-n-slate-11">
          {{ t('WA_BROADCAST.DESCRIPTION') }}
        </p>
      </div>
      <Button
        v-if="!editing && qrInboxes.length"
        icon="i-lucide-plus"
        :label="t('WA_BROADCAST.NEW')"
        sm
        @click="editing = {}"
      />
    </header>

    <div class="flex flex-col gap-4 px-6 pb-8">
      <BroadcastForm
        v-if="editing"
        :broadcast="editing"
        :inboxes="qrInboxes"
        @saved="onSaved"
        @cancel="editing = null"
      />

      <div v-else-if="isLoading" class="flex justify-center py-10">
        <Spinner />
      </div>

      <p
        v-else-if="!qrInboxes.length"
        class="p-4 text-sm rounded-xl outline outline-1 outline-n-weak text-n-slate-11"
      >
        {{ t('WA_BROADCAST.NO_QR_INBOX') }}
      </p>

      <p
        v-else-if="!broadcasts.length"
        class="p-4 text-sm rounded-xl outline outline-1 outline-n-weak text-n-slate-11"
      >
        {{ t('WA_BROADCAST.EMPTY') }}
      </p>

      <div
        v-for="b in editing ? [] : broadcasts"
        :key="b.id"
        class="flex flex-col gap-3 p-4 rounded-xl outline outline-1 outline-n-weak"
      >
        <div class="flex flex-wrap items-center justify-between gap-2">
          <div class="flex items-center min-w-0 gap-2">
            <span class="font-medium truncate text-n-slate-12">{{
              b.name
            }}</span>
            <span
              class="px-2 py-0.5 text-xs rounded-md"
              :class="STATUS_CLASS[b.status]"
            >
              {{ t(`WA_BROADCAST.STATUS.${b.status.toUpperCase()}`) }}
            </span>
            <span class="text-xs text-n-slate-11">
              {{ b.inbox_name }} ·
              {{ t(`WA_BROADCAST.TYPES.${b.message_type.toUpperCase()}`) }}
            </span>
          </div>
          <div class="flex items-center gap-2">
            <Button
              v-if="b.status === 'draft' || b.status === 'paused'"
              :label="
                b.status === 'draft'
                  ? t('WA_BROADCAST.START')
                  : t('WA_BROADCAST.RESUME')
              "
              icon="i-lucide-play"
              teal
              xs
              :is-loading="busyId === b.id"
              @click="act(b, 'start')"
            />
            <Button
              v-if="b.status === 'running'"
              :label="t('WA_BROADCAST.PAUSE')"
              icon="i-lucide-pause"
              amber
              xs
              :is-loading="busyId === b.id"
              @click="act(b, 'pause')"
            />
            <Button
              v-if="b.status === 'draft' || b.status === 'paused'"
              :label="t('WA_BROADCAST.EDIT')"
              slate
              faded
              xs
              @click="editing = b"
            />
            <Button
              v-if="b.status !== 'running'"
              icon="i-lucide-trash-2"
              ruby
              ghost
              xs
              @click="act(b, 'delete')"
            />
          </div>
        </div>

        <p class="text-sm whitespace-pre-line text-n-slate-11 line-clamp-2">
          {{ b.content }}
        </p>

        <div v-if="b.status !== 'draft'" class="flex flex-col gap-1">
          <div class="h-1.5 rounded-full bg-n-slate-3 overflow-hidden">
            <div
              class="h-full bg-n-teal-9"
              :style="{ width: `${progress(b)}%` }"
            />
          </div>
          <span class="text-xs tabular-nums text-n-slate-11">
            {{
              t('WA_BROADCAST.PROGRESS', {
                sent: b.sent_count,
                failed: b.failed_count,
                pending: b.pending_count,
                total: b.total_count,
              })
            }}
          </span>
        </div>

        <p class="text-xs text-n-slate-10">
          {{
            t('WA_BROADCAST.SAFETY_SUMMARY', {
              cap: b.daily_cap,
              today: b.sent_today_on_inbox,
              min: b.min_delay_seconds,
              max: b.max_delay_seconds,
              from: b.send_from_hour,
              to: b.send_to_hour,
            })
          }}
          <span v-if="b.warm_only">
            {{ t('WA_BROADCAST.WARM_ONLY_SHORT') }}
          </span>
        </p>

        <p
          v-if="b.status === 'paused' && b.paused_reason"
          class="text-xs text-n-amber-11"
        >
          {{ t(`WA_BROADCAST.PAUSED_REASON.${b.paused_reason.toUpperCase()}`) }}
        </p>
      </div>
    </div>
  </section>
</template>
