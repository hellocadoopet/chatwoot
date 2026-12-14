<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import SalesDashboardAPI from 'dashboard/api/salesDashboard';
import { formatRM } from 'dashboard/routes/dashboard/conversation/contact/purchases';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';

const { t } = useI18n();
const router = useRouter();
const accountId = useMapGetter('getCurrentAccountId');

const data = ref(null);
const isLoading = ref(true);
const hasError = ref(false);
const now = ref(Date.now());

const fetchData = async () => {
  isLoading.value = !data.value;
  hasError.value = false;
  try {
    const response = await SalesDashboardAPI.get();
    data.value = response.data;
    now.value = Date.now();
  } catch {
    hasError.value = true;
  } finally {
    isLoading.value = false;
  }
};

// Refresh every minute so waiting times stay current on a wall screen.
let timer;
onMounted(() => {
  fetchData();
  timer = setInterval(fetchData, 60000);
});
onUnmounted(() => clearInterval(timer));

const isTeam = computed(() => data.value?.scope === 'team');
const waiting = computed(() => data.value?.waiting || {});
const sales = computed(() => data.value?.sales || {});

// Seconds-since-epoch → "2h 15m" waiting.
const waitedFor = since => {
  if (!since) return '—';
  const minutes = Math.max(0, Math.floor((now.value / 1000 - since) / 60));
  if (minutes < 60) return t('SALES_DASHBOARD.MINUTES', { n: minutes });
  const hours = Math.floor(minutes / 60);
  if (hours < 24)
    return t('SALES_DASHBOARD.HOURS', { h: hours, m: minutes % 60 });
  return t('SALES_DASHBOARD.DAYS', {
    d: Math.floor(hours / 24),
    h: hours % 24,
  });
};
// Waiting over an hour is shown in red, over 15 minutes in amber.
const urgency = since => {
  if (!since) return 'text-n-slate-11';
  const minutes = (now.value / 1000 - since) / 60;
  if (minutes >= 60) return 'text-n-ruby-11';
  if (minutes >= 15) return 'text-n-amber-11';
  return 'text-n-teal-11';
};

const salesCards = computed(() => [
  { key: 'TODAY', ...sales.value.today },
  { key: 'WEEK', ...sales.value.week },
  { key: 'MONTH', ...sales.value.month },
  { key: 'UNPAID', ...sales.value.unpaid, muted: true },
]);

const dailyMax = computed(() =>
  Math.max(1, ...(sales.value.daily || []).map(day => day.total))
);
const shortDay = iso =>
  new Date(`${iso}T00:00:00`).toLocaleDateString(undefined, {
    day: 'numeric',
    month: 'short',
  });

const openConversation = id =>
  router.push(`/app/accounts/${accountId.value}/conversations/${id}`);
</script>

<template>
  <section class="flex flex-col w-full h-full overflow-y-auto bg-n-surface-1">
    <header class="flex items-start justify-between gap-4 px-6 pt-6 pb-4">
      <div class="flex flex-col gap-1">
        <h1 class="text-xl font-medium text-n-slate-12">
          {{ t('SALES_DASHBOARD.HEADER') }}
        </h1>
        <p class="text-sm text-n-slate-11">
          {{
            isTeam
              ? t('SALES_DASHBOARD.DESCRIPTION_TEAM')
              : t('SALES_DASHBOARD.DESCRIPTION_MINE')
          }}
        </p>
      </div>
      <Button
        icon="i-lucide-refresh-cw"
        :label="t('SALES_DASHBOARD.REFRESH')"
        slate
        faded
        sm
        @click="fetchData"
      />
    </header>

    <div v-if="isLoading" class="flex items-center justify-center flex-1">
      <Spinner />
    </div>
    <p v-else-if="hasError" class="px-6 text-sm text-n-ruby-11">
      {{ t('SALES_DASHBOARD.ERROR') }}
    </p>

    <div v-else class="flex flex-col gap-6 px-6 pb-8">
      <!-- Waiting for a reply -->
      <section class="flex flex-col gap-3">
        <h2 class="text-base font-medium text-n-slate-12">
          {{ t('SALES_DASHBOARD.WAITING_TITLE') }}
        </h2>
        <div class="grid gap-3 grid-cols-2 lg:grid-cols-4">
          <div
            class="flex flex-col gap-1 p-4 rounded-xl outline outline-1 outline-n-weak"
          >
            <span class="text-xs text-n-slate-11">
              {{ t('SALES_DASHBOARD.WAITING_TOTAL') }}
            </span>
            <span class="text-2xl font-medium tabular-nums text-n-slate-12">
              {{ waiting.total?.count || 0 }}
            </span>
            <span
              class="text-xs"
              :class="urgency(waiting.total?.oldest_waiting_since)"
            >
              {{
                t('SALES_DASHBOARD.OLDEST', {
                  time: waitedFor(waiting.total?.oldest_waiting_since),
                })
              }}
            </span>
          </div>
          <div
            v-if="isTeam"
            class="flex flex-col gap-1 p-4 rounded-xl outline outline-1 outline-n-weak"
          >
            <span class="text-xs text-n-slate-11">
              {{ t('SALES_DASHBOARD.UNASSIGNED') }}
            </span>
            <span class="text-2xl font-medium tabular-nums text-n-slate-12">
              {{ waiting.unassigned?.count || 0 }}
            </span>
            <span
              class="text-xs"
              :class="urgency(waiting.unassigned?.oldest_waiting_since)"
            >
              {{
                t('SALES_DASHBOARD.OLDEST', {
                  time: waitedFor(waiting.unassigned?.oldest_waiting_since),
                })
              }}
            </span>
          </div>
        </div>

        <div class="grid gap-4 lg:grid-cols-2">
          <div
            class="flex flex-col rounded-xl outline outline-1 outline-n-weak"
          >
            <div
              class="px-4 py-3 text-sm font-medium border-b text-n-slate-12 border-n-weak"
            >
              {{ t('SALES_DASHBOARD.BY_AGENT') }}
            </div>
            <p
              v-if="!waiting.agents?.length"
              class="px-4 py-6 text-sm text-center text-n-slate-10"
            >
              {{ t('SALES_DASHBOARD.ALL_REPLIED') }}
            </p>
            <div
              v-for="agent in waiting.agents"
              :key="agent.id"
              class="flex items-center gap-3 px-4 py-2.5 border-b last:border-b-0 border-n-weak"
            >
              <Avatar
                :name="agent.name"
                :src="agent.thumbnail"
                :size="28"
                rounded-full
              />
              <span class="flex-1 text-sm truncate text-n-slate-12">
                {{ agent.name }}
              </span>
              <span class="text-xs text-n-slate-10">
                {{ t('SALES_DASHBOARD.OPEN_COUNT', { n: agent.open_count }) }}
              </span>
              <span class="text-sm font-medium tabular-nums text-n-slate-12">
                {{
                  t(
                    'SALES_DASHBOARD.WAITING_COUNT',
                    { n: agent.waiting_count },
                    agent.waiting_count
                  )
                }}
              </span>
              <span
                class="w-20 text-xs text-right tabular-nums"
                :class="urgency(agent.oldest_waiting_since)"
              >
                {{ waitedFor(agent.oldest_waiting_since) }}
              </span>
            </div>
          </div>

          <div
            class="flex flex-col rounded-xl outline outline-1 outline-n-weak"
          >
            <div
              class="px-4 py-3 text-sm font-medium border-b text-n-slate-12 border-n-weak"
            >
              {{ t('SALES_DASHBOARD.LONGEST_WAITING') }}
            </div>
            <p
              v-if="!waiting.conversations?.length"
              class="px-4 py-6 text-sm text-center text-n-slate-10"
            >
              {{ t('SALES_DASHBOARD.ALL_REPLIED') }}
            </p>
            <button
              v-for="chat in waiting.conversations"
              :key="chat.id"
              class="flex items-center gap-3 px-4 py-2.5 text-left border-b last:border-b-0 border-n-weak hover:bg-n-alpha-1"
              @click="openConversation(chat.id)"
            >
              <span class="flex-1 min-w-0 text-sm truncate text-n-slate-12">
                {{ chat.contact_name || `#${chat.id}` }}
              </span>
              <span class="text-xs truncate text-n-slate-10">
                {{ chat.assignee_name || t('SALES_DASHBOARD.NOBODY') }}
              </span>
              <span
                class="w-20 text-xs text-right tabular-nums"
                :class="urgency(chat.waiting_since)"
              >
                {{ waitedFor(chat.waiting_since) }}
              </span>
            </button>
          </div>
        </div>
      </section>

      <!-- Sales -->
      <section class="flex flex-col gap-3">
        <h2 class="text-base font-medium text-n-slate-12">
          {{ t('SALES_DASHBOARD.SALES_TITLE') }}
        </h2>
        <div class="grid gap-3 grid-cols-2 lg:grid-cols-4">
          <div
            v-for="card in salesCards"
            :key="card.key"
            class="flex flex-col gap-1 p-4 rounded-xl outline outline-1 outline-n-weak"
          >
            <span class="text-xs text-n-slate-11">
              {{ t(`SALES_DASHBOARD.PERIODS.${card.key}`) }}
            </span>
            <span
              class="text-2xl font-medium tabular-nums"
              :class="card.muted ? 'text-n-amber-11' : 'text-n-slate-12'"
            >
              {{ formatRM(card.total) }}
            </span>
            <span class="text-xs text-n-slate-10">
              {{
                t(
                  'SALES_DASHBOARD.ORDER_COUNT',
                  { n: card.count || 0 },
                  card.count || 0
                )
              }}
            </span>
          </div>
        </div>

        <div class="grid gap-4 lg:grid-cols-2">
          <div
            class="flex flex-col gap-3 p-4 rounded-xl outline outline-1 outline-n-weak"
          >
            <span class="text-sm font-medium text-n-slate-12">
              {{ t('SALES_DASHBOARD.DAILY') }}
            </span>
            <div class="flex items-end gap-1 h-32">
              <div
                v-for="day in sales.daily"
                :key="day.date"
                class="flex flex-col items-center justify-end flex-1 h-full gap-1"
                :title="`${shortDay(day.date)}: ${formatRM(day.total)}`"
              >
                <div
                  class="w-full rounded-t bg-n-brand"
                  :class="day.total ? 'opacity-90' : 'opacity-20'"
                  :style="{
                    height: `${Math.max(2, (day.total / dailyMax) * 100)}%`,
                  }"
                />
              </div>
            </div>
            <div class="flex justify-between text-xs text-n-slate-10">
              <span>{{
                sales.daily?.length && shortDay(sales.daily[0].date)
              }}</span>
              <span>{{ t('SALES_DASHBOARD.TODAY_LABEL') }}</span>
            </div>
          </div>

          <div
            class="flex flex-col rounded-xl outline outline-1 outline-n-weak"
          >
            <div
              class="px-4 py-3 text-sm font-medium border-b text-n-slate-12 border-n-weak"
            >
              {{ t('SALES_DASHBOARD.BY_PIC') }}
            </div>
            <p
              v-if="!sales.by_pic?.length"
              class="px-4 py-6 text-sm text-center text-n-slate-10"
            >
              {{ t('SALES_DASHBOARD.NO_SALES') }}
            </p>
            <div
              v-for="pic in sales.by_pic"
              :key="pic.id || 'none'"
              class="flex items-center gap-3 px-4 py-2.5 border-b last:border-b-0 border-n-weak"
            >
              <span class="flex-1 text-sm truncate text-n-slate-12">
                {{ pic.name || t('SALES_DASHBOARD.NO_PIC') }}
              </span>
              <span class="text-xs text-n-slate-10">
                {{
                  t('SALES_DASHBOARD.ORDER_COUNT', { n: pic.count }, pic.count)
                }}
              </span>
              <span class="text-sm font-medium tabular-nums text-n-slate-12">
                {{ formatRM(pic.total) }}
              </span>
            </div>
          </div>
        </div>
        <p class="text-xs text-n-slate-10">
          {{ t('SALES_DASHBOARD.SALES_NOTE') }}
        </p>
      </section>
    </div>
  </section>
</template>
