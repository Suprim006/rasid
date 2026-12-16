/// Enums that are stored as text carry their stable storage key.
abstract interface class Keyed {
  String get key;
}

T? enumFromKey<T extends Keyed>(Iterable<T> values, String? key) {
  for (final v in values) {
    if (v.key == key) return v;
  }
  return null;
}

enum SourceType implements Keyed {
  retailReceipt('retail_receipt'),
  walletPayment('wallet_payment'),
  bankTransfer('bank_transfer'),
  utilityBill('utility_bill'),
  generic('generic'),
  manual('manual');

  const SourceType(this.key);
  @override
  final String key;
}

enum Status implements Keyed {
  autoAccepted('auto_accepted'),
  needsReview('needs_review'),
  confirmed('confirmed'),
  failedPayment('failed_payment'),
  duplicate('duplicate'),
  rejected('rejected');

  const Status(this.key);
  @override
  final String key;
}

enum Direction implements Keyed {
  outgoing('out'),
  incoming('in'),
  selfTransfer('self_transfer'),
  notMine('not_mine'),
  unknown('unknown');

  const Direction(this.key);
  @override
  final String key;
}

enum PaymentStatus implements Keyed {
  success('success'),
  failed('failed'),
  pending('pending'),
  unknown('unknown');

  const PaymentStatus(this.key);
  @override
  final String key;
}

enum DateSource implements Keyed {
  parsedAd('parsed_ad'),
  parsedBs('parsed_bs'),
  imageTime('image_time'),
  importTime('import_time'),
  user('user');

  const DateSource(this.key);
  @override
  final String key;
}

enum CategoryKind implements Keyed {
  expense('expense'),
  income('income'),
  transfer('transfer'),
  none('none');

  const CategoryKind(this.key);
  @override
  final String key;
}

enum AliasKind implements Keyed {
  merchantName('merchant_name'),
  personName('person_name'),
  phone('phone'),
  walletId('wallet_id'),
  accountTail('account_tail'),
  billerId('biller_id');

  const AliasKind(this.key);
  @override
  final String key;
}

enum CounterpartyKind implements Keyed {
  merchant('merchant'),
  person('person'),
  biller('biller'),
  wallet('wallet'),
  bank('bank');

  const CounterpartyKind(this.key);
  @override
  final String key;
}

/// How an image reached the app.
enum ImageSource implements Keyed {
  camera('camera'),
  gallery('gallery'),
  share('share');

  const ImageSource(this.key);
  @override
  final String key;
}

/// The record fields a user can fix; a fixed field is never overwritten by a re-parse.
enum CorrectionField implements Keyed {
  amount('amount'),
  category('category'),
  merchant('merchant'),
  date('date'),
  direction('direction'),
  status('status');

  const CorrectionField(this.key);
  @override
  final String key;
}
