<script setup>
import { computed, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import WhatsappBroadcastsAPI from 'dashboard/api/whatsappBroadcasts';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  broadcast: { type: Object, required: true },
  inboxes: { type: Array, required: true },
});
const emit = defineEmits(['saved', 'cancel']);

const { t } = useI18n();
const labels = useMapGetter('labels/getLabels');

const b = props.broadcast;
const form = reactive({
  name: b.name || '',
  inbox_id: b.inbox_id || props.inboxes[0]?.id || '',
  message_type: b.message_type || 'text',
  content: b.content || '',
  poll_options: b.poll_options?.length ? [...b.poll_options] : ['', ''],
  label_names: [...(b.label_names || [])],
  warm_only: b.warm_only ?? true,
  daily_cap: b.daily_cap ?? 30,
  min_delay_seconds: b.min_delay_seconds ?? 45,
  max_delay_seconds: b.max_delay_seconds ?? 120,
  send_from_hour: b.send_from_hour ?? 9,
  send_to_hour: b.send_to_hour ?? 21,
  max_consecutive_failures: b.max_consecutive_failures ?? 3,
});
const media = ref(null);
const isSaving = ref(false);
const audienceCount = ref(null);

const TYPES = ['text', 'image', 'video', 'poll'];
const needsMedia = computed(() =>
  ['image', 'video'].includes(form.message_type)
);
const accept = computed(() =>
  form.message_type === 'video' ? 'video/*' : 'image/*'
);

const toggleLabel = name => {
  const i = form.label_names.indexOf(name);
  if (i >= 0) form.label_names.splice(i, 1);
  else form.label_names.push(name);
};

// Live "this will reach N contacts" while the audience settings change.
let previewTimer;
watch(
  () => [form.inbox_id, form.warm_only, form.label_names.join(',')],
  () => {
    clearTimeout(previewTimer);
    previewTimer = setTimeout(async () => {
      try {
        const { data } = await WhatsappBroadcastsAPI.preview({
          inbox_id: form.inbox_id,
          warm_only: form.warm_only,
          'label_names[]': form.label_names,
        });
        audienceCount.value = data.count;
      } catch {
        audienceCount.value = null;
      }
    }, 300);
  },
  { immediate: true }
);

const daysNeeded = computed(() =>
  audienceCount.value
    ? Math.ceil(audienceCount.value / Math.max(1, form.daily_cap))
    : 0
);

const save = async () => {
  isSaving.value = true;
  try {
    const fields = {
      ...form,
      poll_options:
        form.message_type === 'poll'
          ? form.poll_options.filter(o => o.trim())
          : [],
    };
    if (media.value) fields.media = media.value;
    await WhatsappBroadcastsAPI.save(b.id, fields);
    emit('saved');
  } catch (error) {
    const data = error?.response?.data || {};
    useAlert(data.message || data.error || t('WA_BROADCAST.ERROR'));
  } finally {
    isSaving.value = false;
  }
};

const HOURS = Array.from({ length: 25 }, (_, h) => h);
</script>

<template>
  <form
    class="flex flex-col gap-5 p-5 text-sm rounded-xl outline outline-1 outline-n-weak"
    @submit.prevent="save"
  >
    <div class="grid gap-4 md:grid-cols-2">
      <label class="flex flex-col gap-1">
        <span class="text-xs text-n-slate-11">{{
          t('WA_BROADCAST.FORM.NAME')
        }}</span>
        <input
          v-model="form.name"
          type="text"
          required
          class="!mb-0"
          :placeholder="t('WA_BROADCAST.FORM.NAME_PLACEHOLDER')"
        />
      </label>
      <label class="flex flex-col gap-1">
        <span class="text-xs text-n-slate-11">{{
          t('WA_BROADCAST.FORM.NUMBER')
        }}</span>
        <select v-model="form.inbox_id" class="!mb-0">
          <option v-for="inbox in inboxes" :key="inbox.id" :value="inbox.id">
            {{ inbox.name }}
            {{ inbox.phone_number ? `(${inbox.phone_number})` : '' }}
          </option>
        </select>
      </label>
    </div>

    <div class="flex flex-col gap-2">
      <span class="text-xs text-n-slate-11">{{
        t('WA_BROADCAST.FORM.TYPE')
      }}</span>
      <div class="flex flex-wrap gap-2">
        <Button
          v-for="type in TYPES"
          :key="type"
          type="button"
          :label="t(`WA_BROADCAST.TYPES.${type.toUpperCase()}`)"
          xs
          :slate="form.message_type !== type"
          :faded="form.message_type !== type"
          @click="form.message_type = type"
        />
      </div>
    </div>

    <label v-if="needsMedia" class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{
          t(
            `WA_BROADCAST.FORM.${form.message_type === 'video' ? 'VIDEO' : 'IMAGE'}`
          )
        }}
      </span>
      <input
        type="file"
        :accept="accept"
        class="!mb-0"
        @change="media = $event.target.files[0]"
      />
      <a
        v-if="broadcast.media_url && !media"
        :href="broadcast.media_url"
        target="_blank"
        rel="noopener noreferrer"
        class="text-xs text-n-blue-11"
      >
        {{ t('WA_BROADCAST.FORM.CURRENT_FILE') }}
      </a>
    </label>

    <label class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{
          form.message_type === 'poll'
            ? t('WA_BROADCAST.FORM.QUESTION')
            : needsMedia
              ? t('WA_BROADCAST.FORM.CAPTION')
              : t('WA_BROADCAST.FORM.MESSAGE')
        }}
      </span>
      <textarea
        v-model="form.content"
        rows="4"
        class="!mb-0"
        :required="!needsMedia"
      />
    </label>

    <div v-if="form.message_type === 'poll'" class="flex flex-col gap-2">
      <span class="text-xs text-n-slate-11">{{
        t('WA_BROADCAST.FORM.OPTIONS')
      }}</span>
      <div
        v-for="(option, i) in form.poll_options"
        :key="i"
        class="flex items-center gap-2"
      >
        <input
          v-model="form.poll_options[i]"
          type="text"
          class="!mb-0 flex-1"
          :placeholder="t('WA_BROADCAST.FORM.OPTION_N', { n: i + 1 })"
        />
        <Button
          v-if="form.poll_options.length > 2"
          type="button"
          icon="i-lucide-x"
          slate
          ghost
          xs
          @click="form.poll_options.splice(i, 1)"
        />
      </div>
      <Button
        v-if="form.poll_options.length < 12"
        type="button"
        icon="i-lucide-plus"
        :label="t('WA_BROADCAST.FORM.ADD_OPTION')"
        slate
        faded
        xs
        class="self-start"
        @click="form.poll_options.push('')"
      />
    </div>

    <div class="flex flex-col gap-2">
      <span class="text-xs text-n-slate-11">{{
        t('WA_BROADCAST.FORM.AUDIENCE')
      }}</span>
      <div class="flex flex-wrap gap-2">
        <button
          v-for="label in labels"
          :key="label.id"
          type="button"
          class="px-2 py-1 text-xs rounded-md outline outline-1"
          :class="
            form.label_names.includes(label.title)
              ? 'outline-n-blue-9 bg-n-blue-3 text-n-blue-11'
              : 'outline-n-weak text-n-slate-11'
          "
          @click="toggleLabel(label.title)"
        >
          {{ label.title }}
        </button>
        <span v-if="!labels.length" class="text-xs text-n-slate-10">{{
          t('WA_BROADCAST.FORM.NO_LABELS')
        }}</span>
      </div>
      <span class="text-xs text-n-slate-10">{{
        t('WA_BROADCAST.FORM.AUDIENCE_HINT')
      }}</span>
      <label class="flex items-center gap-2">
        <input v-model="form.warm_only" type="checkbox" class="!mb-0" />
        <span>{{ t('WA_BROADCAST.FORM.WARM_ONLY') }}</span>
      </label>
      <span v-if="!form.warm_only" class="text-xs text-n-ruby-11">{{
        t('WA_BROADCAST.FORM.COLD_WARNING')
      }}</span>
      <span
        v-if="audienceCount !== null"
        class="text-sm font-medium text-n-slate-12"
      >
        {{
          t('WA_BROADCAST.FORM.REACH', { n: audienceCount, days: daysNeeded })
        }}
      </span>
    </div>

    <fieldset class="flex flex-col gap-3 p-4 rounded-lg bg-n-slate-2">
      <legend class="px-1 text-xs font-medium text-n-slate-12">
        {{ t('WA_BROADCAST.FORM.SAFETY') }}
      </legend>
      <div class="grid gap-3 grid-cols-2 md:grid-cols-4">
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">{{
            t('WA_BROADCAST.FORM.DAILY_CAP')
          }}</span>
          <input
            v-model.number="form.daily_cap"
            type="number"
            min="1"
            max="200"
            class="!mb-0"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">{{
            t('WA_BROADCAST.FORM.MIN_DELAY')
          }}</span>
          <input
            v-model.number="form.min_delay_seconds"
            type="number"
            min="20"
            class="!mb-0"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">{{
            t('WA_BROADCAST.FORM.MAX_DELAY')
          }}</span>
          <input
            v-model.number="form.max_delay_seconds"
            type="number"
            :min="form.min_delay_seconds"
            class="!mb-0"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">{{
            t('WA_BROADCAST.FORM.MAX_FAILURES')
          }}</span>
          <input
            v-model.number="form.max_consecutive_failures"
            type="number"
            min="1"
            class="!mb-0"
          />
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">{{
            t('WA_BROADCAST.FORM.FROM_HOUR')
          }}</span>
          <select v-model.number="form.send_from_hour" class="!mb-0">
            <option v-for="h in HOURS.slice(0, 24)" :key="h" :value="h">
              {{ `${h}:00` }}
            </option>
          </select>
        </label>
        <label class="flex flex-col gap-1">
          <span class="text-xs text-n-slate-11">{{
            t('WA_BROADCAST.FORM.TO_HOUR')
          }}</span>
          <select v-model.number="form.send_to_hour" class="!mb-0">
            <option v-for="h in HOURS.slice(1)" :key="h" :value="h">
              {{ `${h}:00` }}
            </option>
          </select>
        </label>
      </div>
      <span class="text-xs text-n-slate-10">{{
        t('WA_BROADCAST.FORM.SAFETY_HINT')
      }}</span>
    </fieldset>

    <div class="flex justify-end gap-2">
      <Button
        type="button"
        :label="t('WA_BROADCAST.CANCEL')"
        slate
        faded
        sm
        @click="emit('cancel')"
      />
      <Button
        type="submit"
        :label="t('WA_BROADCAST.SAVE_DRAFT')"
        sm
        :is-loading="isSaving"
      />
    </div>
  </form>
</template>
