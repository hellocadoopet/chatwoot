import { formatRM, purchaseTotal, stageAfterPurchase } from '../purchases';

describe('purchases', () => {
  it('totals amounts and ignores bad values', () => {
    expect(
      purchaseTotal([{ amount: 40 }, { amount: '10.5' }, { amount: 'x' }])
    ).toBe(50.5);
    expect(purchaseTotal(undefined)).toBe(0);
  });

  it('formats ringgit', () => {
    expect(formatRM(1234.5)).toBe('RM 1,234.50');
  });

  describe('stageAfterPurchase', () => {
    it('moves a lead forward when paid or shipped', () => {
      expect(stageAfterPurchase(undefined, 'paid')).toBe('payment_made');
      expect(stageAfterPurchase('closing', 'paid')).toBe('payment_made');
      expect(stageAfterPurchase('closing', 'shipped')).toBe('sent');
      expect(stageAfterPurchase('payment_made', 'delivered')).toBe('sent');
    });

    it('never moves backward or for unpaid', () => {
      expect(stageAfterPurchase('sent', 'paid')).toBeNull();
      expect(stageAfterPurchase('payment_made', 'paid')).toBeNull();
      expect(stageAfterPurchase('closing', 'unpaid')).toBeNull();
    });

    it('leaves removed customers off the board', () => {
      expect(stageAfterPurchase('removed', 'paid')).toBeNull();
    });
  });
});
