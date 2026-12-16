import 'package:flutter/material.dart';

/// The rounded Material glyph for the `icon` name stored on a category (assets/categories.json);
/// an unknown name falls back to a receipt.
IconData categoryIcon(String name) => switch (name) {
  'add_card' => Icons.add_card_rounded,
  'bolt' => Icons.bolt_rounded,
  'build' => Icons.build_rounded,
  'card_giftcard' => Icons.card_giftcard_rounded,
  'directions_bus' => Icons.directions_bus_rounded,
  'family_restroom' => Icons.family_restroom_rounded,
  'help_outline' => Icons.help_outline_rounded,
  'home' => Icons.home_rounded,
  'local_gas_station' => Icons.local_gas_station_rounded,
  'medical_services' => Icons.medical_services_rounded,
  'more_horiz' => Icons.more_horiz_rounded,
  'movie' => Icons.movie_rounded,
  'payments' => Icons.payments_rounded,
  'restaurant' => Icons.restaurant_rounded,
  'savings' => Icons.savings_rounded,
  'school' => Icons.school_rounded,
  'shield' => Icons.shield_rounded,
  'shopping_bag' => Icons.shopping_bag_rounded,
  'shopping_basket' => Icons.shopping_basket_rounded,
  'spa' => Icons.spa_rounded,
  'swap_horiz' => Icons.swap_horiz_rounded,
  'volunteer_activism' => Icons.volunteer_activism_rounded,
  'wifi' => Icons.wifi_rounded,
  _ => Icons.receipt_long_rounded,
};

/// Source-type glyphs (DESIGN_SPEC b6), by the stored `source_type` key.
IconData sourceIcon(String sourceType) => switch (sourceType) {
  'retail_receipt' => Icons.receipt_long_rounded,
  'wallet_payment' => Icons.account_balance_wallet_rounded,
  'bank_transfer' => Icons.account_balance_rounded,
  'utility_bill' => Icons.bolt_rounded,
  'manual' => Icons.edit_note_rounded,
  _ => Icons.description_rounded,
};
