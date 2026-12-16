/// Field confidence per rule (BUILD_SPEC 6.2). Rule scores, not probabilities.
const Map<String, double> ruleConfidence = {
  'amount_keyword_priority1': 0.95,
  'amount_keyword_lower': 0.85,
  'amount_largest': 0.5,
  'merchant_seed': 0.95,
  'merchant_first_row': 0.6,
  'date_parsed': 0.95,
  'date_ambiguous': 0.6,
  'date_from_image': 0.3,
  'date_from_import': 0.1,
  'status_word': 0.95,
  'status_phrase': 0.85,
  'txn_ref_labelled': 0.95,
  'merchant_labelled': 0.9,
  'merchant_attribute': 0.85,
};

const double crossCheckFailFactor = 0.6;

/// An amount read from a row with a repaired digit keeps full confidence only
/// if some numeric cross-check on the record passed.
const double ocrFixFactor = 0.8;

/// min(required) x product(cross-check factors): pass 1.0, fail 0.6, absent 1.0.
double combine(Iterable<double> required, Iterable<bool?> checks) {
  var c = required.isEmpty ? 0.0 : required.reduce((a, b) => a < b ? a : b);
  for (final k in checks) {
    if (k == false) c *= crossCheckFailFactor;
  }
  return c;
}
