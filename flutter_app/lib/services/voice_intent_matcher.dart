// Pure Tamil, English, and Tanglish keyword matcher (no paid AI).
// Reused pattern from reference voice assistant, rewritten for car owners.

enum CarVoiceIntent { location, lastTrip, alerts, fuelPrice, renewal, unknown }

(CarVoiceIntent, String) matchCarVoiceIntent(String text) {
  final t = text.toLowerCase().trim();
  final hasTamilScript = RegExp(r'[\u0B80-\u0BFF]').hasMatch(t);

  bool any(List<String> words) => words.any((w) => t.contains(w));

  if (any(['renewal', 'insurance', 'puc', 'rc', 'fc', 'document', 'expiry', 'புதுப்பிப்பு', 'காப்பீடு', 'ஆவணம்'])) {
    return (CarVoiceIntent.renewal, hasTamilScript ? 'ta' : 'en');
  }
  if (any(['fuel', 'petrol', 'diesel', 'price', 'பெட்ரோல்', 'டீசல்', 'எரிபொருள்', 'விலை'])) {
    return (CarVoiceIntent.fuelPrice, hasTamilScript ? 'ta' : 'en');
  }
  if (any(['alert', 'warning', 'theft', 'safe', 'எச்சரிக்கை', 'பாதுகாப்பு', 'திருட்டு'])) {
    return (CarVoiceIntent.alerts, hasTamilScript ? 'ta' : 'en');
  }
  if (any(['trip', 'drive', 'journey', 'distance', 'km', 'பயணம்', 'தூரம்'])) {
    return (CarVoiceIntent.lastTrip, hasTamilScript ? 'ta' : 'en');
  }
  if (any(['where', 'location', 'spot', 'enga', 'irukku', 'எங்கே', 'எங்க', 'இடம்'])) {
    final isTanglish = any(['enga', 'irukku']);
    return (CarVoiceIntent.location, (hasTamilScript || isTanglish) ? 'ta' : 'en');
  }
  return (CarVoiceIntent.unknown, hasTamilScript ? 'ta' : 'en');
}

String buildVoiceReply(CarVoiceIntent intent, Map<String, dynamic> data, String lang) {
  final ta = lang == 'ta';
  final name = (data['vehicle_name'] ?? (ta ? 'உங்கள் கார்' : 'Your car')).toString();

  switch (intent) {
    case CarVoiceIntent.location:
      final lat = data['latitude'];
      final lon = data['longitude'];
      if (lat == null || lon == null) {
        return ta
            ? '$name இருப்பிடத் தகவல் தற்போது கிடைக்கவில்லை.'
            : 'Location is not available for $name yet.';
      }
      final live = data['is_live'] == true;
      final speed = data['speed_kmh'];
      final latStr = (lat as num).toStringAsFixed(4);
      final lonStr = (lon as num).toStringAsFixed(4);
      if (ta) {
        return live
            ? '$name தற்போது $latStr, $lonStr இடத்தில் உள்ளது${speed != null ? ', வேகம் ${(speed as num).toStringAsFixed(0)} கிமீ/ம' : ''}.'
            : '$name கடைசியாக $latStr, $lonStr இடத்தில் இருந்தது (தற்போது ஆஃப்லைன்).';
      }
      return live
          ? '$name is live at $latStr, $lonStr${speed != null ? ', speed ${(speed as num).toStringAsFixed(0)} km/h' : ''}.'
          : '$name was last seen at $latStr, $lonStr (currently offline).';

    case CarVoiceIntent.lastTrip:
      final km = data['last_trip_km'];
      if (km == null) {
        return ta ? 'இன்னும் பயணங்கள் பதிவாகவில்லை.' : 'No trips recorded yet.';
      }
      final kmStr = (km as num).toStringAsFixed(1);
      return ta
          ? 'கடைசி பயணம் $kmStr கிலோமீட்டர்.'
          : 'Your last trip was $kmStr kilometres.';

    case CarVoiceIntent.alerts:
      final unread = (data['unread_alerts'] as num?)?.toInt() ?? 0;
      if (unread == 0) {
        return ta ? 'புதிய எச்சரிக்கைகள் எதுவும் இல்லை.' : 'You have no unread alerts.';
      }
      final latest = ta ? data['latest_alert_ta'] : data['latest_alert_en'];
      return ta
          ? '$unread புதிய எச்சரிக்கைகள் உள்ளன. சமீபத்தியது: ${latest ?? ''}'
          : 'You have $unread unread alerts. Latest: ${latest ?? ''}';

    case CarVoiceIntent.fuelPrice:
      final petrol = data['petrol_price'];
      final diesel = data['diesel_price'];
      final dt = data['fuel_price_date'];
      if (petrol == null && diesel == null) {
        return ta
            ? 'எரிபொருள் விலை தற்போது கிடைக்கவில்லை.'
            : 'Fuel price is not available right now.';
      }
      return ta
          ? 'பெட்ரோல் ₹${petrol ?? '—'}, டீசல் ₹${diesel ?? '—'} (தேதி: ${dt ?? '—'}).'
          : 'Petrol is ₹${petrol ?? '—'}, diesel is ₹${diesel ?? '—'} as of ${dt ?? '—'}.';

    case CarVoiceIntent.renewal:
      final docType = data['next_renewal_type'];
      final exp = data['next_renewal_date'];
      if (docType == null || exp == null) {
        return ta
            ? 'புதுப்பிப்பு ஆவணங்கள் எதுவும் சேர்க்கப்படவில்லை.'
            : 'No renewal documents added yet.';
      }
      return ta
          ? 'அடுத்த புதுப்பிப்பு ${docType.toString().toUpperCase()}, காலாவதி தேதி $exp.'
          : 'Next renewal is ${docType.toString().toUpperCase()}, expiring on $exp.';

    case CarVoiceIntent.unknown:
      return ta
          ? 'இடம், கடைசி பயணம், எச்சரிக்கைகள், எரிபொருள் விலை அல்லது புதுப்பிப்பு தேதி பற்றி கேளுங்கள்.'
          : 'Ask about location, last trip, alerts, fuel price, or next renewal.';
  }
}
