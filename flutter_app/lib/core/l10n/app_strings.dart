/// Complete English and Tamil UI strings for Find My Vehicle (Aurora Slate v2).
///
/// Honesty rules:
/// - Never invent data; show "Not available" when a value is missing.
/// - Refer to hardware simply as "GPS tracker".
/// - Never promise 24/7 support or unverified hardware features.
class AppStrings {
  final bool isTamil;
  const AppStrings(this.isTamil);

  String get appName => isTamil ? 'என் வாகனம்' : 'Find My Vehicle';
  String get tagline => isTamil
      ? 'எளிமையான கண்காணிப்பு, பாதுகாப்பு & கார் பராமரிப்பு'
      : 'Simple live tracking, safety & smart car care';
  String get notAvailable => isTamil ? 'கிடைக்கவில்லை' : 'Not available';
  String get gpsTracker => isTamil ? 'GPS டிராக்கர்' : 'GPS tracker';
  String get ok => isTamil ? 'சரி' : 'OK';
  String get cancel => isTamil ? 'ரத்து' : 'Cancel';
  String get save => isTamil ? 'சேமி' : 'Save';
  String get edit => isTamil ? 'திருத்து' : 'Edit';
  String get retry => isTamil ? 'மீண்டும் முயற்சி' : 'Retry';
  String get delete => isTamil ? 'நீக்கு' : 'Delete';
  String get active => isTamil ? 'தேர்ந்தெடுக்கப்பட்டது' : 'Active';
  String get switchCar => isTamil ? 'காரை மாற்று' : 'Switch';
  String get loading => isTamil ? 'ஏற்றுகிறது...' : 'Loading...';

  // Bottom 5 tabs
  String get navHome => isTamil ? 'முகப்பு' : 'Home';
  String get navTrips => isTamil ? 'பயணங்கள்' : 'Trips';
  String get navSafety => isTamil ? 'பாதுகாப்பு' : 'Safety';
  String get navVehicle => isTamil ? 'வாகனம்' : 'Vehicle';
  String get navProfile => isTamil ? 'சுயவிவரம்' : 'Profile';

  // Auth
  String get loginTitle => isTamil ? 'மீண்டும் வருக' : 'Welcome back';
  String get signupTitle => isTamil ? 'புதிய கணக்கை உருவாக்கு' : 'Create your account';
  String get authSubtitle => isTamil
      ? 'உங்கள் மின்னஞ்சல் மூலம் பாதுகாப்பாக உள்நுழையவும்.'
      : 'Sign in securely with your email and password.';
  String get emailLabel => isTamil ? 'மின்னஞ்சல்' : 'Email address';
  String get passwordLabel => isTamil ? 'கடவுச்சொல்' : 'Password';
  String get fullNameLabel => isTamil ? 'உங்கள் பெயர்' : 'Full name';
  String get loginBtn => isTamil ? 'உள்நுழை' : 'Sign in';
  String get signupBtn => isTamil ? 'பதிவு செய்க' : 'Create account';
  String get switchToSignup => isTamil ? 'புதியவரா? கணக்கை உருவாக்கு' : 'New here? Create an account';
  String get switchToLogin => isTamil ? 'கணக்கு உள்ளதா? உள்நுழை' : 'Already have an account? Sign in';
  String get authNotConfigured => isTamil
      ? 'Supabase இன்னும் இணைக்கப்படவில்லை. BACKEND_URL, SUPABASE_URL, SUPABASE_ANON_KEY ஆகியவற்றை --dart-define மூலம் வழங்கவும்.'
      : 'Supabase is not configured yet. Pass SUPABASE_URL and SUPABASE_ANON_KEY with --dart-define to sign in.';
  String get invalidEmail => isTamil ? 'சரியான மின்னஞ்சலை உள்ளிடவும்' : 'Enter a valid email address';
  String get shortPassword => isTamil ? 'குறைந்தது 6 எழுத்துகள் தேவை' : 'Password must be at least 6 characters';

  // Home
  String get greetingMorning => isTamil ? 'வணக்கம்' : 'Hello';
  String get voiceBtn => isTamil ? 'குரல்' : 'Voice';
  String get liveStatus => isTamil ? 'நேரடி' : 'LIVE';
  String get moving => isTamil ? 'இயங்குகிறது' : 'Moving';
  String get idle => isTamil ? 'எஞ்சின் ஆன்' : 'Idle';
  String get parked => isTamil ? 'நிறுத்தப்பட்டது' : 'Parked';
  String get offline => isTamil ? 'ஆஃப்லைன்' : 'Offline';
  String get notLinked => isTamil ? 'இணைக்கப்படவில்லை' : 'Not linked';
  String get speed => isTamil ? 'வேகம்' : 'Speed';
  String get ignition => isTamil ? 'எஞ்சின்' : 'Ignition';
  String get ignitionOn => isTamil ? 'ஆன்' : 'On';
  String get ignitionOff => isTamil ? 'ஆஃப்' : 'Off';
  String get lastUpdated => isTamil ? 'புதுப்பிப்பு' : 'Updated';
  String get mapLiveTitle => isTamil ? 'நேரடி வரைபடம்' : 'Live Map';
  String get mapsKeyMissing => isTamil
      ? 'Google Maps API விசை இன்னும் சேர்க்கப்படவில்லை.'
      : 'Google Maps key not added yet.';
  String get waitingFirstFix => isTamil
      ? 'GPS டிராக்கரிலிருந்து முதல் இடத் தகவல் இன்னும் வரவில்லை.'
      : 'Waiting for first location from your GPS tracker.';
  String get coordsLabel => isTamil ? 'ஆயத்தொலைவு' : 'Coords';
  String get refreshMap => isTamil ? 'புதுப்பி' : 'Refresh';
  String get viewOnMap => isTamil ? 'வரைபடத்தில் பார்' : 'View on map';
  String get allCarsMapTitle => isTamil ? 'அனைத்து கார்கள் வரைபடம்' : 'All cars map';
  String get noLocationYet => isTamil ? 'இன்னும் இடம் இல்லை' : 'No location yet';
  String get stoppedStatus => isTamil ? 'நிறுத்தப்பட்டது' : 'Stopped';
  String get fitAllCars => isTamil ? 'அனைத்தும்' : 'Fit all';
  String get regNoShort => isTamil ? 'பதிவு எண்' : 'Reg no.';
  String get osmAttribution => '© OpenStreetMap contributors';
  String get noCarsWithLocationTitle =>
      isTamil ? 'இன்னும் எந்த காருக்கும் இடம் இல்லை' : 'No car locations yet';
  String get noCarsWithLocationBody => isTamil
      ? 'GPS டிராக்கர்கள் இடத் தகவலை அனுப்பியவுடன் அவை இங்கே தோன்றும். போலி இடங்கள் காட்டப்படாது.'
      : 'Cars appear on the map once their GPS tracker sends a real location. No fake positions are shown.';
  String carsOnMapCount(int count) =>
      isTamil ? '$count வரைபடத்தில்' : '$count on map';
  String get setActiveCar => isTamil ? 'இந்த காரைத் தேர்ந்தெடு' : 'Select this car';
  String get noLocationCarsTitle => isTamil ? 'இடம் இல்லாத கார்கள்' : 'Without location yet';

  // Quick actions
  String get quickActions => isTamil ? 'விரைவு செயல்கள்' : 'Quick actions';
  String get qaLocate => isTamil ? 'இடம்' : 'Locate';
  String get qaTrips => isTamil ? 'பயணங்கள்' : 'Trips';
  String get qaSafety => isTamil ? 'பாதுகாப்பு' : 'Safety';
  String get qaVehicle => isTamil ? 'வாகனம்' : 'Vehicle';
  String get qaVoice => isTamil ? 'குரல்' : 'Voice';

  // Home KPIs
  String get overviewTitle => isTamil ? 'இன்றைய சுருக்கம்' : 'Today at a glance';
  String get todaysTrips => isTamil ? 'இன்றைய பயணங்கள்' : "Today's trips";
  String get fuelCost => isTamil ? 'எரிபொருள் செலவு' : 'Fuel cost';
  String get estimatePhase3 => isTamil ? 'மதிப்பீடு • கட்டம் 3' : 'Estimate • Phase 3';
  String get alerts => isTamil ? 'எச்சரிக்கைகள்' : 'Alerts';
  String get phase2Label => isTamil ? 'கட்டம் 2' : 'Phase 2';
  String get nextRenewal => isTamil ? 'அடுத்த புதுப்பிப்பு' : 'Next renewal';
  String get phase3Label => isTamil ? 'கட்டம் 3' : 'Phase 3';
  String get phase5Label => isTamil ? 'கட்டம் 5' : 'Phase 5';
  String get linkNowHint => isTamil ? 'GPS டிராக்கரை இணைக்க வாகன தாவலைத் திறக்கவும்.' : 'Link your GPS tracker in the Vehicle tab to start live tracking.';
  String tripsCountValue(int count, double km) => isTamil
      ? '$count • ${km.toStringAsFixed(1)} கிமீ'
      : '$count • ${km.toStringAsFixed(1)} km';

  // Empty, offline & error states
  String get noCarTitle => isTamil ? 'உங்கள் முதல் காரைச் சேர்க்கவும்' : 'Add your first car';
  String get noCarBody => isTamil
      ? 'காரைச் சேர்த்து உங்கள் GPS டிராக்கரை IMEI மற்றும் செயல்படுத்தும் குறியீடு மூலம் இணைக்கவும்.'
      : 'Add your car and link your GPS tracker with its IMEI and activation code.';
  String get addCarBtn => isTamil ? 'காரைச் சேர்' : 'Add car';
  String get offlineBanner => isTamil
      ? 'ஆஃப்லைன் — பழைய GPS இடத்தை நேரடியாகக் காட்ட மாட்டோம்.'
      : 'Offline — stale GPS data is never shown as live.';
  String get errorTitle => isTamil ? 'தகவலைப் பெற முடியவில்லை' : 'Something went wrong';
  String get errorGeneric => isTamil
      ? 'இணையம் அல்லது சேவையகத்தைச் சரிபார்த்து மீண்டும் முயற்சிக்கவும்.'
      : 'Please check your connection or server and try again.';

  // Trips
  String get tripsTitle => isTamil ? 'பயணங்கள்' : 'Trips';
  String get tripsSubtitle => isTamil ? 'உண்மையான GPS பயணப் பதிவுகள்' : 'Recorded routes & driving history';
  String get noTripsTitle => isTamil ? 'இன்னும் பயணங்கள் இல்லை' : 'No trips yet';
  String get noTripsBody => isTamil
      ? 'GPS டிராக்கர் இயக்கத் தகவலை அனுப்பியவுடன் பாதை, தூரம் மற்றும் நேரம் இங்கே தோன்றும்.'
      : 'Once your GPS tracker reports movement, routes, distance, and duration will appear here.';
  String get tripActive => isTamil ? 'இப்போது இயங்குகிறது' : 'In progress';
  String get tripCompleted => isTamil ? 'முடிந்தது' : 'Completed';
  String get distance => isTamil ? 'தூரம்' : 'Distance';
  String get duration => isTamil ? 'நேரம்' : 'Duration';
  String get avgSpeed => isTamil ? 'சராசரி' : 'Avg speed';
  String get maxSpeed => isTamil ? 'அதிகபட்சம்' : 'Max speed';
  String get routePoints => isTamil ? 'பாதை புள்ளிகள்' : 'Route points';
  String get totalTrips => isTamil ? 'மொத்த பயணங்கள்' : 'Total trips';
  String get totalDistance => isTamil ? 'மொத்த தூரம்' : 'Total km';
  String get tapForRoute => isTamil ? 'வரைபட பாதையைப் பார்க்க தட்டவும்' : 'Tap to view route';

  // Safety
  String get safetyTitle => isTamil ? 'பாதுகாப்பு' : 'Safety';
  String get safetySubtitle => isTamil
      ? 'கட்டம் 2-இல் முழுமையாக செயல்படும்'
      : 'Full alerts & trusted contacts arrive in Phase 2';
  String get safetyHeroTitle => isTamil ? 'பாதுகாப்பு மையம் தயார் நிலையில்' : 'Protection status';
  String get safetyHeroBody => isTamil
      ? 'உண்மையான GPS டிராக்கர் சோதனைக்குப் பின்னரே எச்சரிக்கைகள் இயக்கப்படும்.'
      : 'Hardware alerts are enabled only after real tracker testing.';
  String get safetyPrivacyTitle => isTamil ? 'குடும்ப தனியுரிமை வாக்குறுதி' : 'Family privacy promise';
  String get safetyPrivacyNote => isTamil
      ? 'நம்பிக்கைக்குரிய குடும்ப உறுப்பினர்கள் எச்சரிக்கை மற்றும் அந்த எச்சரிக்கையின் இடத்தை மட்டுமே பெறுவார்கள். நேரடி கண்காணிப்பு அல்லது பயண வரலாறை பார்க்க முடியாது.'
      : 'Trusted contacts receive only the alert and the location snapshot in that alert — never live tracking or trip history.';
  String get geofenceLabel => isTamil ? 'பாதுகாப்பு எல்லை' : 'Geofences';
  String get geofenceDesc => isTamil ? 'நுழைவு / வெளியேறும் எச்சரிக்கைகள்' : 'Safe zone entry & exit alerts';
  String get theftAlertLabel => isTamil ? 'திருட்டு / நகர்வு எச்சரிக்கை' : 'Unexpected movement';
  String get theftAlertDesc => isTamil ? 'நிறுத்திய கார் நகர்ந்தால் எச்சரிக்கை' : 'Alerts when a parked car moves';
  String get tamperAlertLabel => isTamil ? 'டிராக்கர் துண்டிப்பு' : 'Tracker tamper alerts';
  String get tamperAlertDesc => isTamil ? 'மின் துண்டிப்பு சோதனைக்கு பின்' : 'Requires verified tracker support';
  String get drivingLabel => isTamil ? 'ஓட்டுநர் நடத்தை' : 'Driving behaviour';
  String get drivingDesc => isTamil ? 'அதிவேகம், திடீர் பிரேக் சோதனைக்கு பின்' : 'Overspeed, harsh brake & accel';
  String get trustedContactsLabel => isTamil ? 'குடும்ப தொடர்புகள்' : 'Trusted family contacts';
  String get trustedContactsDesc => isTamil ? 'அழைப்பை ஏற்றால் மட்டுமே எச்சரிக்கை' : 'Alerts only after invite accepted';
  String get voiceAlertLabel => isTamil ? 'குரல் எச்சரிக்கைகள்' : 'Voice alerts';
  String get voiceAlertDesc => isTamil ? 'செயலி மூடியபோதும் (Android அனுமதிப்படி)' : 'When app is closed (OS limits apply)';
  String get needsVerification => isTamil ? 'சோதனை தேவை' : 'Needs test';

  // Vehicle
  String get vehicleTitle => isTamil ? 'வாகனம்' : 'My garage';
  String get vehicleSubtitle => isTamil ? 'கார்கள், GPS டிராக்கர் & பராமரிப்பு' : 'Cars, GPS tracker & care';
  String get editCarTitle => isTamil ? 'கார் விவரம் திருத்து' : 'Edit car';
  String get confirmDeleteTitle => isTamil ? 'காரை நீக்கவா?' : 'Delete this car?';
  String get confirmDeleteBody => isTamil
      ? 'இந்த காரின் விவரமும் இணைப்பும் நீக்கப்படும். இதை மாற்ற முடியாது.'
      : 'This removes the car and its tracker link from your account.';
  String get linkTrackerBtn => isTamil ? 'GPS டிராக்கரை இணை' : 'Link GPS tracker';
  String get unlinkTrackerBtn => isTamil ? 'துண்டி' : 'Unlink';
  String get confirmUnlinkTitle => isTamil ? 'GPS டிராக்கரை துண்டிக்கவா?' : 'Unlink GPS tracker?';
  String get confirmUnlinkBody => isTamil
      ? 'இந்த காரிலிருந்து நேரடி இருப்பிடப் புதுப்பிப்புகள் நிற்கும்.'
      : 'Live updates will stop for this car until linked again.';
  String get imeiLabel => isTamil ? 'IMEI எண் (8–20 இலக்கங்கள்)' : 'IMEI number (8–20 digits)';
  String get activationCodeLabel => isTamil ? 'செயல்படுத்தும் குறியீடு' : 'Activation code';
  String get linkHint => isTamil
      ? 'ஒரு GPS டிராக்கரை ஒரு கணக்கிற்கு மட்டுமே இணைக்க முடியும். சாதனத்துடன் வழங்கிய குறியீட்டை உள்ளிடவும்.'
      : 'One GPS tracker can belong to only one account. Enter the code given with the device.';
  String get invalidImei => isTamil ? '8 முதல் 20 இலக்கங்களை உள்ளிடவும்' : 'Enter 8 to 20 digits only';
  String get emptyCode => isTamil ? 'செயல்படுத்தும் குறியீட்டை உள்ளிடவும்' : 'Enter the activation code';
  String get emptyCarName => isTamil ? 'காரின் பெயரை உள்ளிடவும்' : 'Enter a car name';
  String get invalidMileage => isTamil ? 'சரியான மைலேஜ் எண்ணை உள்ளிடவும்' : 'Enter a valid positive mileage';
  String get carNameLabel => isTamil ? 'காரின் பெயர்' : 'Car name';
  String get regNumberLabel => isTamil ? 'பதிவு எண் (எ.கா. TN01AB1234)' : 'Registration no. (e.g. TN01AB1234)';
  String get cityLabel => isTamil ? 'நகரம்' : 'City';
  String get mileageLabel => isTamil ? 'மைலேஜ் (km/L)' : 'Mileage (km/L)';
  String get fuelTypeLabel => isTamil ? 'எரிபொருள் வகை' : 'Fuel type';
  String get healthSection => isTamil ? 'ஆரோக்கியம் & சென்சார்கள்' : 'Health & sensors';
  String get careSection => isTamil ? 'ஆவணங்கள் & பராமரிப்பு' : 'Documents & care';
  String get fuelLevelLabel => isTamil ? 'எரிபொருள் அளவு' : 'Fuel level';
  String get faultCodesLabel => isTamil ? 'தவறு குறியீடுகள்' : 'Fault codes';
  String get batteryLabel => isTamil ? 'பேட்டரி மின்னழுத்தம்' : 'Battery voltage';
  String get docsLabel => isTamil ? 'ஆவணங்கள் (RC, FC, Insurance, PUC)' : 'Documents (RC, FC, Insurance, PUC)';
  String get maintLabel => isTamil ? 'பராமரிப்பு (சர்வீஸ், ஆயில், டயர்)' : 'Maintenance (Service, Oil, Tyres)';
  String get engineCutoffLabel => isTamil ? 'எஞ்சின் நிறுத்தம் (Remote cut-off)' : 'Remote engine cut-off';
  String get engineCutoffOff => isTamil ? 'முடக்கப்பட்டது • ரிலே சோதனை தேவை' : 'Off • Needs relay & test';

  // Assistant
  String get assistantTitle => isTamil ? 'குரல் உதவி' : 'Voice assistant';
  String get assistantBody => isTamil
      ? 'கட்டம் 4-இல் தமிழ் மற்றும் ஆங்கில குரல் உதவி (speech_to_text, flutter_tts, கட்டண AI இல்லை) இணையும். இடம், கடைசி பயணம், எச்சரிக்கைகள், எரிபொருள் விலை, புதுப்பிப்பு தேதிகளைக் கேட்கலாம்.'
      : 'Tamil and English voice assistant (speech_to_text, flutter_tts, no paid AI) arrives in Phase 4. Ask for location, last trip, alerts, fuel price, and renewal dates.';

  // Profile
  String get profileTitle => isTamil ? 'சுயவிவரம்' : 'Profile';
  String get profileSubtitle => isTamil ? 'அமைப்புகள் & கணக்கு' : 'Account & app preferences';
  String get carsCountLabel => isTamil ? 'கார்கள்' : 'Cars';
  String get appearance => isTamil ? 'தோற்றம்' : 'Appearance';
  String get darkMode => isTamil ? 'இருள்' : 'Dark';
  String get lightMode => isTamil ? 'வெளிச்சம்' : 'Light';
  String get languageLabel => isTamil ? 'மொழி' : 'Language';
  String get englishOption => 'English';
  String get tamilOption => 'தமிழ்';
  String get connectionLabel => isTamil ? 'சேவையக இணைப்பு' : 'Backend connection';
  String get connectedLabel => isTamil ? 'இணையப்பட்டது' : 'Reachable';
  String get unreachableLabel => isTamil ? 'இணைக்க முடியவில்லை' : 'Unreachable';
  String get signOut => isTamil ? 'வெளியேறு' : 'Sign out';
  String get confirmSignOutTitle => isTamil ? 'வெளியேறவா?' : 'Sign out?';
  String get confirmSignOutBody => isTamil
      ? 'மீண்டும் பார்க்க மின்னஞ்சல் மூலம் உள்நுழைய வேண்டும்.'
      : 'You will need your email and password to sign back in.';
  String get phase1Note => isTamil ? 'கட்டம் 1 • அடிப்படை கண்காணிப்பு' : 'Phase 1 • Core tracking';
  String get helpNote => isTamil
      ? 'உதவி மற்றும் டிக்கெட் படிவம் கட்டம் 4-இல் இணையும் (24/7 சேவை வாக்குறுதி இல்லை).'
      : 'In-app help & ticket form arrives in Phase 4 (no 24/7 support promise).';
  String get carSaved => isTamil ? 'கார் சேமிக்கப்பட்டது' : 'Car saved';
  String get trackerLinked => isTamil ? 'GPS டிராக்கர் இணைக்கப்பட்டது' : 'GPS tracker linked';
}
