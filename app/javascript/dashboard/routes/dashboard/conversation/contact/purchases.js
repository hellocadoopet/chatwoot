// Manual purchase records kept in contact.additional_attributes.purchases.

export const PAYMENT_METHODS = [
  'cod',
  'bank_transfer',
  'shopee',
  'cash',
  'other',
];
export const PURCHASE_STATUSES = ['unpaid', 'paid', 'shipped', 'delivered'];

const PIPELINE_ORDER = [
  'new_lead',
  'replied',
  'potential',
  'closing',
  'payment_made',
  'sent',
];

export const purchaseTotal = purchases =>
  (Array.isArray(purchases) ? purchases : []).reduce(
    (sum, purchase) => sum + (Number(purchase.amount) || 0),
    0
  );

export const formatRM = value =>
  `RM ${Number(value || 0).toLocaleString('en-MY', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`;

// Stage a purchase moves the customer to, or null to leave it: paid -> Payment made,
// shipped / delivered -> Sent. Only ever moves forward; 'removed' customers stay off the board.
export const stageAfterPurchase = (currentStage, status) => {
  const target = {
    paid: 'payment_made',
    shipped: 'sent',
    delivered: 'sent',
  }[status];
  if (!target || currentStage === 'removed') return null;
  const current = PIPELINE_ORDER.indexOf(currentStage);
  return current >= PIPELINE_ORDER.indexOf(target) ? null : target;
};
