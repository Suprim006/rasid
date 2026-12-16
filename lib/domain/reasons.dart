/// Stable reason codes with one plain sentence each (shown on the review card).
enum Reason {
  ocrDigitFix(
    'ocr_digit_fix',
    'We fixed letters that looked like digits in an amount.',
  ),
  oddGrouping(
    'odd_grouping',
    'An amount has unusual comma placement, so it may be misread.',
  ),
  ambiguousDate('ambiguous_date', 'The date could be day/month or month/day.'),
  dateFromImage(
    'date_from_image',
    'No date was found on the bill, so the photo date was used.',
  ),
  dateFromImport(
    'date_from_import',
    'No date was found on the bill, so today was used.',
  ),
  bsOutOfRange(
    'bs_out_of_range',
    'The Nepali (BS) date is outside the years we can convert safely.',
  ),
  billNotPayment(
    'bill_not_payment',
    'This looks like a bill, not proof that you paid it. Did you pay this?',
  ),
  genericParser(
    'generic_parser',
    'We did not recognise this kind of bill, so every field is a guess.',
  ),
  noOwnerProfile(
    'no_owner_profile',
    'Your name and phone are not set up yet, so we cannot tell whether you paid or were paid.',
  ),
  weakOwnerMatch(
    'weak_owner_match',
    'Only part of a masked name or number matched you.',
  ),
  missingAmount('missing_amount', 'We could not find the amount.'),
  missingMerchant('missing_merchant', 'We could not find who was paid.'),
  missingStatus(
    'missing_status',
    'We could not tell whether the payment went through.',
  ),
  missingRef('missing_ref', 'We could not find a transaction id.'),
  missingCounterparty(
    'missing_counterparty',
    'We could not find who the other side is.',
  ),
  amountTie('amount_tie', 'Two different amounts both look like the total.'),
  amountGuessed(
    'amount_guessed',
    "We couldn't find the word 'Total', so we guessed the biggest amount.",
  ),
  merchantGuessed(
    'merchant_guessed',
    'We guessed the shop name from the top of the bill.',
  ),
  statusPending('status_pending', 'The payment is still pending.'),
  statusUnknown(
    'status_unknown',
    'We could not tell whether the payment succeeded.',
  ),
  vatMismatch(
    'vat_mismatch',
    "The VAT does not match the bill's own subtotal.",
  ),
  totalMismatch('total_mismatch', 'Subtotal, VAT and total do not add up.'),
  itemsMismatch('items_mismatch', 'The items do not add up to the subtotal.'),
  cashMismatch(
    'cash_mismatch',
    'Cash given minus change does not equal the total.',
  ),
  feeMismatch('fee_mismatch', 'Amount plus charge does not equal the total.'),
  feeIncluded('fee_included', 'The total includes a service charge.'),
  notMine('not_mine', "This looks like someone else's payment."),
  directionUnknown(
    'direction_unknown',
    'We could not tell if money went out or came in.',
  ),
  nonNpr(
    'non_npr',
    'The amount is not in rupees, so it is not counted in totals.',
  ),
  negativeTotal('negative_total', 'The total is negative.'),
  largeUnchecked(
    'large_unchecked',
    'The amount is over Rs 1,00,000 and nothing on the bill confirms it.',
  ),
  possibleDuplicate(
    'possible_duplicate',
    'This may be the same payment as one already added.',
  ),
  refund('refund', 'This is a refund and reduces your spending.'),
  amountWordsMismatch(
    'amount_words_mismatch',
    'The amount in words does not match the amount in figures.',
  ),
  categoryUncertain(
    'category_uncertain',
    'The category is a guess from a word that can mean more than one thing.',
  );

  const Reason(this.code, this.sentence);
  final String code;
  final String sentence;

  static Reason? fromCode(String code) {
    for (final r in values) {
      if (r.code == code) return r;
    }
    return null;
  }
}
