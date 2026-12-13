<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';

const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});

const STAGES = [
  'new_lead',
  'replied',
  'potential',
  'closing',
  'payment_made',
  'sent',
];
const TIERS = ['Regular', 'Silver', 'Gold', 'VIP'];

const { t } = useI18n();
const store = useStore();
const agents = useMapGetter('agents/getAgents');

const attrs = computed(() => props.contact.additional_attributes || {});

// Free-text fields are edited locally and saved on blur.
const followUpNote = ref('');
const memberName = ref('');
const address = ref('');
watch(
  () => props.contact.id,
  () => {
    followUpNote.value = attrs.value.follow_up_note || '';
    memberName.value = attrs.value.member_name || '';
    address.value = attrs.value.address || '';
  },
  { immediate: true }
);

// <input type="datetime-local"> works in local time without a zone.
const toLocalInput = iso => {
  if (!iso) return '';
  const date = new Date(iso);
  const offset = date.getTimezoneOffset() * 60000;
  return new Date(date - offset).toISOString().slice(0, 16);
};
const followUpLocal = computed(() => toLocalInput(attrs.value.follow_up_at));
const isOverdue = computed(
  () =>
    attrs.value.follow_up_at && new Date(attrs.value.follow_up_at) < new Date()
);

const save = async changes => {
  try {
    await store.dispatch('contacts/update', {
      id: props.contact.id,
      additional_attributes: changes,
    });
    useAlert(t('CONTACT_PANEL.CLIENT_INFO.SAVED'));
  } catch {
    useAlert(t('CONTACT_PANEL.CLIENT_INFO.SAVE_ERROR'));
  }
};

const saveIfChanged = (key, value) => {
  const next = value.trim() || null;
  if (next !== (attrs.value[key] || null)) save({ [key]: next });
};

const onStage = e =>
  save({
    pipeline_stage: e.target.value || null,
    pipeline_stage_at: new Date().toISOString(),
  });
const onPic = e => save({ pic_user_id: Number(e.target.value) || null });
const onFollowUp = e =>
  save({
    follow_up_at: e.target.value
      ? new Date(e.target.value).toISOString()
      : null,
  });
const onTier = e => save({ member_tier: e.target.value || null });
const onBirthday = e => save({ birthday: e.target.value || null });

onMounted(() => {
  if (!agents.value.length) store.dispatch('agents/get');
});
</script>

<template>
  <div class="flex flex-col gap-3 px-2 pb-2 text-sm">
    <label class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{ t('CONTACT_PANEL.CLIENT_INFO.STAGE') }}
      </span>
      <select
        :value="attrs.pipeline_stage || ''"
        class="!mb-0 !h-8 !py-0"
        @change="onStage"
      >
        <option value="">{{ t('CONTACT_PANEL.CLIENT_INFO.NO_STAGE') }}</option>
        <option v-for="stage in STAGES" :key="stage" :value="stage">
          {{ t(`PIPELINE.STAGES.${stage.toUpperCase()}`) }}
        </option>
      </select>
    </label>
    <label class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{ t('CONTACT_PANEL.CLIENT_INFO.PIC') }}
      </span>
      <select
        :value="attrs.pic_user_id || ''"
        class="!mb-0 !h-8 !py-0"
        @change="onPic"
      >
        <option value="">{{ t('CONTACT_PANEL.CLIENT_INFO.NO_PIC') }}</option>
        <option v-for="agent in agents" :key="agent.id" :value="agent.id">
          {{ agent.available_name || agent.name }}
        </option>
      </select>
    </label>
    <div class="flex flex-col gap-1">
      <span class="flex items-center gap-2 text-xs text-n-slate-11">
        {{ t('CONTACT_PANEL.CLIENT_INFO.FOLLOW_UP') }}
        <span
          v-if="isOverdue"
          class="px-1.5 rounded bg-n-ruby-3 text-n-ruby-11 font-medium"
        >
          {{ t('CONTACT_PANEL.CLIENT_INFO.OVERDUE') }}
        </span>
      </span>
      <input
        type="datetime-local"
        :value="followUpLocal"
        class="!mb-0 !h-8 !py-0"
        @change="onFollowUp"
      />
      <input
        v-model="followUpNote"
        type="text"
        class="!mb-0 !h-8 !py-0"
        :placeholder="t('CONTACT_PANEL.CLIENT_INFO.FOLLOW_UP_NOTE')"
        @blur="saveIfChanged('follow_up_note', followUpNote)"
        @keyup.enter="$event.target.blur()"
      />
    </div>
    <label class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{ t('CONTACT_PANEL.CLIENT_INFO.MEMBER_NAME') }}
      </span>
      <input
        v-model="memberName"
        type="text"
        class="!mb-0 !h-8 !py-0"
        @blur="saveIfChanged('member_name', memberName)"
        @keyup.enter="$event.target.blur()"
      />
    </label>
    <label class="flex flex-col gap-1">
      <span class="text-xs text-n-slate-11">
        {{ t('CONTACT_PANEL.CLIENT_INFO.ADDRESS') }}
      </span>
      <textarea
        v-model="address"
        rows="2"
        class="!mb-0 !py-1.5 text-sm resize-none"
        :placeholder="t('CONTACT_PANEL.CLIENT_INFO.ADDRESS_PLACEHOLDER')"
        @blur="saveIfChanged('address', address)"
      />
    </label>
    <div class="grid grid-cols-2 gap-2">
      <label class="flex flex-col gap-1">
        <span class="text-xs text-n-slate-11">
          {{ t('CONTACT_PANEL.CLIENT_INFO.MEMBER_TIER') }}
        </span>
        <select
          :value="attrs.member_tier || ''"
          class="!mb-0 !h-8 !py-0"
          @change="onTier"
        >
          <option value="">—</option>
          <option v-for="tier in TIERS" :key="tier" :value="tier">
            {{ tier }}
          </option>
        </select>
      </label>
      <label class="flex flex-col gap-1">
        <span class="text-xs text-n-slate-11">
          {{ t('CONTACT_PANEL.CLIENT_INFO.BIRTHDAY') }}
        </span>
        <input
          type="date"
          :value="attrs.birthday || ''"
          class="!mb-0 !h-8 !py-0"
          @change="onBirthday"
        />
      </label>
    </div>
  </div>
</template>
