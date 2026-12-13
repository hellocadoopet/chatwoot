<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import {
  PAYMENT_METHODS,
  PURCHASE_STATUSES,
  formatRM,
  purchaseTotal,
  stageAfterPurchase,
} from './purchases';

const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const store = useStore();

const attrs = computed(() => props.contact.additional_attributes || {});
// [{ id, date: 'YYYY-MM-DD', item, quantity, amount, payment_method, status, tracking }], newest first.
const purchases = computed(() =>
  Array.isArray(attrs.value.purchases) ? attrs.value.purchases : []
);
const total = computed(() => purchaseTotal(purchases.value));

const today = () => new Date().toISOString().slice(0, 10);
const emptyForm = () => ({
  id: null,
  date: today(),
  item: '',
  quantity: 1,
  amount: '',
  payment_method: 'cod',
  status: 'paid',
  tracking: '',
});
const form = ref(emptyForm());
const isFormOpen = ref(false);
const isSaving = ref(false);
// The record being edited, kept as a JSON snapshot: the contact is reloaded in the background, so object
// references change, and records saved before ids existed can only be matched by content.
const editing = ref(null);
// Field order can differ after a reload (Postgres jsonb reorders keys), so compare with sorted keys.
const fingerprint = record =>
  JSON.stringify(
    Object.keys(record)
      .sort()
      .map(key => [key, record[key]])
  );
const sameRecord = (a, b) =>
  a.id && b.id ? a.id === b.id : fingerprint(a) === fingerprint(b);
// Every record except the first one that matches `target`.
const without = target => {
  const index = purchases.value.findIndex(p => sameRecord(p, target));
  return purchases.value.filter((_, i) => i !== index);
};

const openNew = () => {
  editing.value = null;
  form.value = emptyForm();
  isFormOpen.value = true;
};
const openEdit = purchase => {
  editing.value = JSON.parse(JSON.stringify(purchase));
  form.value = { ...emptyForm(), ...purchase };
  isFormOpen.value = true;
};
const closeForm = () => {
  isFormOpen.value = false;
};

const save = async changes => {
  isSaving.value = true;
  try {
    await store.dispatch('contacts/update', {
      id: props.contact.id,
      additional_attributes: changes,
    });
    useAlert(t('CONTACT_PANEL.PURCHASES.SAVED'));
    return true;
  } catch {
    useAlert(t('CONTACT_PANEL.PURCHASES.SAVE_ERROR'));
    return false;
  } finally {
    isSaving.value = false;
  }
};

const submit = async () => {
  if (!form.value.item.trim()) return;
  const entry = {
    ...form.value,
    id: form.value.id || `p${Date.now()}`,
    item: form.value.item.trim(),
    tracking: form.value.tracking.trim(),
    quantity: Math.max(1, Number(form.value.quantity) || 1),
    amount: Number(form.value.amount) || 0,
    date: form.value.date || today(),
  };
  const others = editing.value ? without(editing.value) : purchases.value;
  const next = [entry, ...others].sort((a, b) => b.date.localeCompare(a.date));
  const changes = { purchases: next };
  // A paid / shipped purchase moves the customer forward on the sales pipeline (never backward).
  const stage = stageAfterPurchase(attrs.value.pipeline_stage, entry.status);
  if (stage) {
    changes.pipeline_stage = stage;
    changes.pipeline_stage_at = new Date().toISOString();
  }
  if (await save(changes)) closeForm();
};

const remove = purchase => save({ purchases: without(purchase) });

const statusClass = status =>
  ({
    unpaid: 'bg-n-amber-3 text-n-amber-11',
    paid: 'bg-n-teal-3 text-n-teal-11',
    shipped: 'bg-n-blue-3 text-n-blue-11',
    delivered: 'bg-n-alpha-2 text-n-slate-11',
  })[status] || 'bg-n-alpha-2 text-n-slate-11';
</script>

<template>
  <div class="flex flex-col gap-2 px-2 pb-2 text-sm">
    <div class="flex items-center justify-between">
      <span class="text-xs text-n-slate-12">
        <template v-if="purchases.length">
          {{
            t(
              'CONTACT_PANEL.PURCHASES.SUMMARY',
              { count: purchases.length, total: formatRM(total) },
              purchases.length
            )
          }}
        </template>
        <span v-else class="text-n-slate-10">
          {{ t('CONTACT_PANEL.PURCHASES.EMPTY') }}
        </span>
      </span>
      <button
        v-if="!isFormOpen"
        class="text-xs text-n-brand hover:underline"
        @click="openNew"
      >
        {{ t('CONTACT_PANEL.PURCHASES.ADD') }}
      </button>
    </div>

    <div
      v-if="isFormOpen"
      class="flex flex-col gap-1.5 p-2 rounded-lg bg-n-alpha-1"
    >
      <input
        v-model="form.item"
        type="text"
        class="!mb-0 !h-8 !py-0"
        :placeholder="t('CONTACT_PANEL.PURCHASES.ITEM')"
      />
      <div class="grid grid-cols-3 gap-1.5">
        <label class="flex flex-col gap-0.5 col-span-1">
          <span class="text-xs text-n-slate-11">
            {{ t('CONTACT_PANEL.PURCHASES.QUANTITY') }}
          </span>
          <input
            v-model="form.quantity"
            type="number"
            min="1"
            class="!mb-0 !h-8 !py-0"
          />
        </label>
        <label class="flex flex-col gap-0.5 col-span-2">
          <span class="text-xs text-n-slate-11">
            {{ t('CONTACT_PANEL.PURCHASES.AMOUNT') }}
          </span>
          <input
            v-model="form.amount"
            type="number"
            min="0"
            step="0.01"
            class="!mb-0 !h-8 !py-0"
          />
        </label>
      </div>
      <div class="grid grid-cols-2 gap-1.5">
        <label class="flex flex-col gap-0.5">
          <span class="text-xs text-n-slate-11">
            {{ t('CONTACT_PANEL.PURCHASES.PAYMENT') }}
          </span>
          <select v-model="form.payment_method" class="!mb-0 !h-8 !py-0">
            <option
              v-for="method in PAYMENT_METHODS"
              :key="method"
              :value="method"
            >
              {{
                t(
                  `CONTACT_PANEL.PURCHASES.PAYMENT_METHODS.${method.toUpperCase()}`
                )
              }}
            </option>
          </select>
        </label>
        <label class="flex flex-col gap-0.5">
          <span class="text-xs text-n-slate-11">
            {{ t('CONTACT_PANEL.PURCHASES.STATUS') }}
          </span>
          <select v-model="form.status" class="!mb-0 !h-8 !py-0">
            <option
              v-for="status in PURCHASE_STATUSES"
              :key="status"
              :value="status"
            >
              {{
                t(`CONTACT_PANEL.PURCHASES.STATUSES.${status.toUpperCase()}`)
              }}
            </option>
          </select>
        </label>
      </div>
      <div class="grid grid-cols-2 gap-1.5">
        <label class="flex flex-col gap-0.5">
          <span class="text-xs text-n-slate-11">
            {{ t('CONTACT_PANEL.PURCHASES.DATE') }}
          </span>
          <input v-model="form.date" type="date" class="!mb-0 !h-8 !py-0" />
        </label>
        <label class="flex flex-col gap-0.5">
          <span class="text-xs text-n-slate-11">
            {{ t('CONTACT_PANEL.PURCHASES.TRACKING') }}
          </span>
          <input
            v-model="form.tracking"
            type="text"
            class="!mb-0 !h-8 !py-0"
            :placeholder="t('CONTACT_PANEL.PURCHASES.TRACKING_PLACEHOLDER')"
          />
        </label>
      </div>
      <div class="flex gap-1.5">
        <button
          class="flex-1 h-7 text-xs font-medium rounded-md bg-n-brand text-white disabled:opacity-50"
          :disabled="!form.item.trim() || isSaving"
          @click="submit"
        >
          {{
            editing
              ? t('CONTACT_PANEL.PURCHASES.UPDATE')
              : t('CONTACT_PANEL.PURCHASES.SAVE')
          }}
        </button>
        <button
          class="h-7 px-3 text-xs rounded-md bg-n-alpha-2 text-n-slate-12"
          @click="closeForm"
        >
          {{ t('CONTACT_PANEL.PURCHASES.CANCEL') }}
        </button>
      </div>
    </div>

    <ul v-if="purchases.length" class="flex flex-col gap-1.5">
      <li
        v-for="purchase in purchases"
        :key="purchase.id || `${purchase.date}-${purchase.item}`"
        class="flex flex-col gap-1 p-2 rounded-lg cursor-pointer outline outline-1 outline-n-weak hover:outline-n-strong group"
        :title="t('CONTACT_PANEL.PURCHASES.EDIT_HINT')"
        @click="openEdit(purchase)"
      >
        <div class="flex items-center gap-2">
          <span class="flex-1 text-xs font-medium truncate text-n-slate-12">
            {{
              (purchase.quantity || 1) > 1
                ? t('CONTACT_PANEL.PURCHASES.QTY_ITEM', {
                    quantity: purchase.quantity,
                    item: purchase.item,
                  })
                : purchase.item
            }}
          </span>
          <span class="text-xs tabular-nums text-n-slate-12">
            {{ formatRM(purchase.amount) }}
          </span>
          <button
            class="invisible text-n-slate-10 hover:text-n-ruby-11 group-hover:visible"
            :title="t('CONTACT_PANEL.PURCHASES.REMOVE')"
            @click.stop="remove(purchase)"
          >
            <span class="i-lucide-x size-3" />
          </button>
        </div>
        <div
          class="flex flex-wrap items-center gap-1.5 text-xs text-n-slate-10"
        >
          <span class="tabular-nums">{{ purchase.date }}</span>
          <span
            v-if="purchase.status"
            class="px-1.5 rounded"
            :class="statusClass(purchase.status)"
          >
            {{
              t(
                `CONTACT_PANEL.PURCHASES.STATUSES.${purchase.status.toUpperCase()}`
              )
            }}
          </span>
          <span v-if="purchase.payment_method">
            {{
              t(
                `CONTACT_PANEL.PURCHASES.PAYMENT_METHODS.${purchase.payment_method.toUpperCase()}`
              )
            }}
          </span>
          <span v-if="purchase.tracking" class="truncate">
            · {{ purchase.tracking }}
          </span>
        </div>
      </li>
    </ul>
  </div>
</template>
