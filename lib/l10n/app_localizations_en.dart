// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String greeting(String period) {
    String _temp0 = intl.Intl.selectLogic(period, {
      'day': 'Hello',
      'other': 'Good evening',
    });
    return '$_temp0';
  }

  @override
  String greetingName(String period, String name) {
    String _temp0 = intl.Intl.selectLogic(period, {
      'day': 'Hello, $name',
      'other': 'Good evening, $name',
    });
    return '$_temp0';
  }

  @override
  String get welcomeTitle => 'Never miss a birthday again';

  @override
  String get welcomeMessage =>
      'AnKi reminds you 7 days before and on the day, and gets your message ready.';

  @override
  String get welcomeStart => 'Get started';

  @override
  String get welcomeHaveAccount => 'I already have an account';

  @override
  String get authTitle => 'Welcome back';

  @override
  String get authMessage => 'Sign in to get back to your birthdays.';

  @override
  String get authLockedMessage => 'Unlock AnKi to get back to your birthdays.';

  @override
  String get authUnlock => 'Unlock';

  @override
  String get loginWithGoogle => 'Continue with Google';

  @override
  String get loginWithEmail => 'Continue with email';

  @override
  String get noAccountYet => 'No account yet?';

  @override
  String get signUp => 'Sign up';

  @override
  String get signIn => 'Sign in';

  @override
  String get firstName => 'First name';

  @override
  String get lastName => 'Last name';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get showPassword => 'Show password';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get fullName => 'Full name';

  @override
  String get fullNameHint => 'Lea Martin, Grandma…';

  @override
  String get birthdayDate => 'Birthday';

  @override
  String birthdayDateHint(String order) {
    String _temp0 = intl.Intl.selectLogic(order, {
      'monthFirst': 'MM/DD or MM/DD/YYYY',
      'other': 'DD/MM or DD/MM/YYYY',
    });
    return '$_temp0';
  }

  @override
  String get birthYearOptional => 'The year is optional';

  @override
  String birthDatePreview(String date) {
    return '$date';
  }

  @override
  String birthDatePreviewAge(String date, int age) {
    String _temp0 = intl.Intl.pluralLogic(
      age,
      locale: localeName,
      other: '$date · turns $age',
    );
    return '$_temp0';
  }

  @override
  String get birthDateIncomplete => 'Enter the day and month';

  @override
  String get birthYearDigits => 'Write the year with 4 digits';

  @override
  String get birthDateInvalid => 'This date doesn\'t exist';

  @override
  String get birthDateFuture => 'This date is in the future';

  @override
  String get groups => 'Groups';

  @override
  String groupPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people',
      one: '$count person',
      zero: 'Nobody',
    );
    return '$_temp0';
  }

  @override
  String get groupPreset => 'Offered to everyone';

  @override
  String get groupsErrorTitle => 'Groups unavailable';

  @override
  String get editGroup => 'Edit group';

  @override
  String get deleteGroup => 'Delete group';

  @override
  String groupDeleted(String name) {
    return '“$name” deleted';
  }

  @override
  String get family => 'Family';

  @override
  String get friend => 'Friends';

  @override
  String get colleague => 'Work';

  @override
  String get other => 'Other';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get add => 'Add';

  @override
  String get newBirthday => 'New birthday';

  @override
  String get editBirthday => 'Edit';

  @override
  String heroAgeUnit(int age) {
    String _temp0 = intl.Intl.pluralLogic(
      age,
      locale: localeName,
      other: 'years',
      one: 'year',
    );
    return '$_temp0';
  }

  @override
  String ageInYears(int age) {
    String _temp0 = intl.Intl.pluralLogic(
      age,
      locale: localeName,
      other: '$age years old',
      one: '$age year old',
    );
    return '$_temp0';
  }

  @override
  String get requiredField => 'Required field';

  @override
  String get signOut => 'Sign out';

  @override
  String get signOutConfirmation => 'Are you sure you want to sign out?';

  @override
  String get errorSavingBirthday =>
      'Your change couldn\'t be saved. Check your connection and try again.';

  @override
  String get errorSavingGroup =>
      'Couldn\'t save the group. Check your connection and try again.';

  @override
  String get today => 'Today 🎉';

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String get yesterday => 'Yesterday';

  @override
  String inDays(int days) {
    return 'In $days days';
  }

  @override
  String get connectionError => 'Couldn\'t sign you in. Try again in a moment.';

  @override
  String get errorPasswordReset =>
      'The link couldn\'t be sent. Try again in a moment.';

  @override
  String get registrationError =>
      'Couldn\'t create your account. Try again in a moment.';

  @override
  String get loginTitle => 'Sign in with email';

  @override
  String get signUpTitle => 'Create an account';

  @override
  String get signInButton => 'Sign in';

  @override
  String get signUpButton => 'Sign up';

  @override
  String get signUpMessage => 'Your birthdays will follow you to every phone.';

  @override
  String get loginMessage => 'Your birthdays are waiting for you.';

  @override
  String get haveAccount => 'Already have an account?';

  @override
  String get settings => 'Settings';

  @override
  String get settingsProfile => 'Profile';

  @override
  String get settingsPreferences => 'Preferences';

  @override
  String get settingsBirthdays => 'Birthdays';

  @override
  String get settingsSecurity => 'Security';

  @override
  String get settingsAccount => 'Account';

  @override
  String get language => 'Language';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageEnglish => 'English';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get pseudo => 'Nickname';

  @override
  String get pseudoHelper => 'The name AnKi greets you with';

  @override
  String get savePseudo => 'Save nickname';

  @override
  String get pseudoSaved => 'Nickname saved';

  @override
  String birthdayDeleted(String name) {
    return '$name removed from your birthdays';
  }

  @override
  String get alreadyWished => 'Already wished';

  @override
  String get wished => 'Wished';

  @override
  String birthdayWished(String name) {
    return '$name got your wishes';
  }

  @override
  String get wish => 'Send wishes';

  @override
  String get wishMessageTitle => 'Wish message';

  @override
  String get wishMessageEdit => 'Edit the wish message';

  @override
  String get wishMessageField => 'Message';

  @override
  String get wishMessageHelper =>
      'Suggested first on the day and the day after. You can still edit it before sending.';

  @override
  String get wishMessageRestored => 'Suggested messages restored';

  @override
  String get wishMessageReset => 'Go back to suggested messages';

  @override
  String get errorSharing => 'Couldn\'t open sharing. Please try again.';

  @override
  String get undo => 'Undo';

  @override
  String get delete => 'Delete';

  @override
  String get newGroup => 'New group';

  @override
  String get groupName => 'Group name';

  @override
  String get groupNameHint => 'Neighbours, book club…';

  @override
  String get groupNameTaken => 'This group already exists';

  @override
  String get createGroup => 'Create';

  @override
  String get groupTone => 'Colour';

  @override
  String get toneBlue => 'Blue';

  @override
  String get toneGreen => 'Green';

  @override
  String get toneOrange => 'Orange';

  @override
  String get toneViolet => 'Violet';

  @override
  String get toneCyan => 'Cyan';

  @override
  String get tonePink => 'Pink';

  @override
  String get toneAmber => 'Amber';

  @override
  String get toneTeal => 'Teal';

  @override
  String get moduleBirthdays => 'Birthdays';

  @override
  String get moduleBirthdaysShort => 'B-days';

  @override
  String get moduleBooks => 'Books';

  @override
  String get moduleBirthdaysDescription =>
      'Who celebrates what, and when to wish them';

  @override
  String get moduleBooksDescription =>
      'Your series: the latest volume, the next one and its release date';

  @override
  String moduleDiscoveryTitle(String name) {
    return 'New · $name';
  }

  @override
  String get moduleBooksDiscoveryMessage =>
      'Follow your series: the latest volume you bought, the next one and its release date.';

  @override
  String get moduleDiscoveryLater => 'Later';

  @override
  String get moduleDiscoveryTry => 'Try it';

  @override
  String get modules => 'Modules';

  @override
  String modulesActiveCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count on',
      one: '1 on',
    );
    return '$_temp0';
  }

  @override
  String get modulesIntro =>
      'Choose what AnKi does for you. A module you turn off keeps your data.';

  @override
  String get modulesLoading => 'Loading modules';

  @override
  String get modulesErrorTitle => 'Modules unavailable';

  @override
  String get moduleAlwaysOn => 'Always on';

  @override
  String moduleEraseData(String module) {
    return 'Erase $module data…';
  }

  @override
  String moduleEraseTitle(String module) {
    return 'Erase $module data?';
  }

  @override
  String moduleEraseConfirmation(String module) {
    return 'Everything you saved in $module will be erased from your account, on all your devices. This can\'t be undone.';
  }

  @override
  String get moduleErase => 'Erase';

  @override
  String get moduleEraseInProgress => 'Erasing…';

  @override
  String moduleErased(String module) {
    return '$module data erased';
  }

  @override
  String moduleEraseError(String module) {
    return 'The $module data couldn\'t be erased. Check your connection and try again.';
  }

  @override
  String moduleDisabledNotice(String module) {
    return 'The $module module is off';
  }

  @override
  String get moduleEnable => 'Turn on';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get addBirthday => 'Add a birthday';

  @override
  String get agendaSoon => 'Next 7 days';

  @override
  String agendaLine(String date, int age) {
    String _temp0 = intl.Intl.pluralLogic(
      age,
      locale: localeName,
      other: '$date · turns $age',
    );
    return '$_temp0';
  }

  @override
  String countdownDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'In $days days',
      one: 'Tomorrow',
      zero: 'Today',
    );
    return '$_temp0';
  }

  @override
  String orbitDaysUnit(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'days',
      one: 'day',
    );
    return '$_temp0';
  }

  @override
  String heroCelebrating(int age) {
    String _temp0 = intl.Intl.pluralLogic(
      age,
      locale: localeName,
      other: 'turns $age today',
      one: 'turns $age today',
    );
    return '$_temp0';
  }

  @override
  String get heroCelebratingNoAge => 'has a birthday today';

  @override
  String get searchTooltip => 'Search';

  @override
  String get searchHint => 'Search a name';

  @override
  String noSearchResults(String query) {
    return 'No results for “$query”';
  }

  @override
  String get noFilterResults => 'No birthdays with these filters';

  @override
  String addNamed(String name) {
    return 'Add “$name”';
  }

  @override
  String get clearFilters => 'Clear filters';

  @override
  String get close => 'Close';

  @override
  String get choosePhoto => 'Choose a photo';

  @override
  String get emptyBirthdaysTitle => 'Who do you want to celebrate?';

  @override
  String get emptyBirthdaysMessage =>
      'Bring in your contacts\' birthdays all at once, no typing.';

  @override
  String get chooseFromContacts => 'Choose from my contacts';

  @override
  String get addByHand => 'Add by hand';

  @override
  String get contactsPrivacy =>
      'Importing only reads names and birthdays. After that, AnKi can link someone you add by hand to your contact of the same name; the number stays on this phone.';

  @override
  String get bookTitle => 'Title';

  @override
  String get bookUntitled => 'Unknown title';

  @override
  String get deleteAccount => 'Delete my account';

  @override
  String get deleteAccountTitle => 'Delete Account';

  @override
  String get deleteAccountConfirmation =>
      'Are you sure you want to delete your account? This action is irreversible and will delete all your data.';

  @override
  String get deleteAccountPasswordPrompt => 'To confirm, enter your password.';

  @override
  String get deleteAccountGooglePrompt =>
      'To confirm, Google will ask you to pick your account.';

  @override
  String get deleteAccountInProgress => 'Deleting…';

  @override
  String get deleteAccountWrongPassword => 'Incorrect password.';

  @override
  String get importContacts => 'Import contacts';

  @override
  String get contactImportTitle => 'Your contacts';

  @override
  String contactImportFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count birthdays found. Untick the ones you don\'t want to follow.',
      one: '1 birthday found. Untick it if you don\'t want to follow it.',
    );
    return '$_temp0';
  }

  @override
  String get contactImportAllKnown =>
      'All your contacts\' birthdays are already in AnKi.';

  @override
  String contactImportSelectAll(int count) {
    return 'Select all ($count)';
  }

  @override
  String get contactImportKnown => 'Already in AnKi';

  @override
  String contactImportDetail(String date, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$date · in $days days',
      one: '$date · tomorrow',
      zero: '$date · today',
    );
    return '$_temp0';
  }

  @override
  String contactImportAdd(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count birthdays',
      one: 'Add 1 birthday',
      zero: 'Add',
    );
    return '$_temp0';
  }

  @override
  String birthdayAdded(String name) {
    return '$name added to your birthdays';
  }

  @override
  String get personView => 'View';

  @override
  String personTurning(int age) {
    String _temp0 = intl.Intl.pluralLogic(
      age,
      locale: localeName,
      other: 'Turns $age',
      one: 'Turns $age',
    );
    return '$_temp0';
  }

  @override
  String get personWishes => 'Wishes';

  @override
  String personWishedIn(int year) {
    return 'Wished in $year';
  }

  @override
  String personWishRemoved(int year) {
    return '$year wish removed';
  }

  @override
  String get personMissingTitle => 'Birthday not found';

  @override
  String get personMissingMessage =>
      'It was probably deleted. Your birthdays are waiting on the home screen.';

  @override
  String get personErrorTitle => 'Can\'t show this birthday';

  @override
  String get personBackHome => 'Back to home';

  @override
  String birthdaysAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count birthdays added',
      one: '1 birthday added',
    );
    return '$_temp0';
  }

  @override
  String get contactImportDeniedTitle => 'AnKi can\'t see your contacts';

  @override
  String get contactImportDeniedMessage =>
      'Allow access to choose who to add, or add your people by hand.';

  @override
  String get contactImportBlockedMessage =>
      'Allow Contacts in the app\'s settings, then come back here. You can also add your people by hand.';

  @override
  String get contactImportAllow => 'Allow access';

  @override
  String get openAppSettings => 'Open settings';

  @override
  String get contactImportEmptyTitle => 'No birthdays in your contacts';

  @override
  String get contactImportEmptyMessage =>
      'Add dates to your contacts, or add your people here by hand.';

  @override
  String get contactImportErrorTitle => 'Couldn\'t read your contacts';

  @override
  String get contactImportErrorMessage => 'Try again in a moment.';

  @override
  String get retry => 'Try again';

  @override
  String get sport => 'Sport';

  @override
  String get school => 'School';

  @override
  String get ogs => 'OG\'s';

  @override
  String get gaming => 'Gaming';

  @override
  String get goat => 'GOAT';

  @override
  String get doggo => 'Doggo';

  @override
  String get internet => 'Internet';

  @override
  String get bff => 'BFF';

  @override
  String get celebrity => 'Celebrity';

  @override
  String get favorite => 'Favorite';

  @override
  String get couple => 'Couple';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get resetPasswordNeedsEmail => 'Enter your e-mail to get the link';

  @override
  String resetPasswordSent(String email) {
    return 'E-mail sent to $email';
  }

  @override
  String get resetPasswordSentHint =>
      'Open its link to choose a new password. Nothing yet? Check the address and your spam folder.';

  @override
  String get resetPasswordResend => 'Send the link again';

  @override
  String get biometricConnexion => 'Biometric connexion';

  @override
  String get biometricConnexionDescription => 'Use your fingerprint to sign in';

  @override
  String get biometricReason => 'Scan your fingerprint to sign in';

  @override
  String get biometricError => 'Couldn\'t check your fingerprint. Try again.';

  @override
  String get biometricRevoked =>
      'Biometric login is no longer valid. Sign in again to continue.';

  @override
  String get attention => 'Attention';

  @override
  String get signOutAnonymousWarning =>
      'By signing out, you will lose all your saved birthdays because you are using a guest account. Do you want to continue?';

  @override
  String get saveMyData => 'Save my data';

  @override
  String get dataSavedSuccess => 'Account saved';

  @override
  String get deleteAndLeave => 'Delete and leave';

  @override
  String guestBackupTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Keep your $count birthdays',
      one: 'Keep your birthday',
    );
    return '$_temp0';
  }

  @override
  String guestBackupMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'For now, they only live on this phone. With your Google account, you\'ll find them everywhere.',
      one: 'For now, it only lives on this phone. With your Google account, you\'ll find it everywhere.',
    );
    return '$_temp0';
  }

  @override
  String get guestBackupAction => 'Save with Google';

  @override
  String get guestBackupTakenTitle =>
      'This Google account is already used by AnKi';

  @override
  String guestBackupTakenMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Your $count birthdays stay on this phone: nothing is lost. To save them, choose another Google account.',
      one: 'Your birthday stays on this phone: nothing is lost. To save it, choose another Google account.',
    );
    return '$_temp0';
  }

  @override
  String get guestBackupOtherAccount => 'Choose another account';

  @override
  String guestBackupDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Your $count birthdays are saved',
      one: 'Your birthday is saved',
    );
    return '$_temp0';
  }

  @override
  String guestBackupMergeMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Open it with your $count birthdays: those it already has won\'t be doubled. You can also choose another Google account.',
      one: 'Open it with your birthday: if it\'s already there, it won\'t be doubled. You can also choose another Google account.',
    );
    return '$_temp0';
  }

  @override
  String guestBackupMergeAction(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Open this account with my $count birthdays',
      one: 'Open this account with my birthday',
    );
    return '$_temp0';
  }

  @override
  String guestMergeDone(int added, int known) {
    String _temp0 = intl.Intl.pluralLogic(
      added,
      locale: localeName,
      other: '$added birthdays added to this account',
      one: '1 birthday added to this account',
      zero: 'Nothing to add',
    );
    String _temp1 = intl.Intl.pluralLogic(
      known,
      locale: localeName,
      other: ' · $known were already there',
      one: ' · 1 was already there',
      zero: '',
    );
    return '$_temp0$_temp1';
  }

  @override
  String get guestMergeOffline =>
      'No connection: your birthdays stay on this phone. Try again once you\'re online.';

  @override
  String get guestMergeFailed =>
      'Opening the account didn\'t work: your birthdays stay on this phone. Try again.';

  @override
  String get guestMergeIncomplete =>
      'Account opened, but your birthdays couldn\'t be added to it.';

  @override
  String get biometricEnabled => 'Biometric login enabled';

  @override
  String get biometricDisabled => 'Biometric login disabled';

  @override
  String get errorWeakPassword => 'Password too weak. Choose a longer one.';

  @override
  String get errorEmailAlreadyInUse =>
      'This email already has an account. Sign in instead.';

  @override
  String get errorInvalidEmail => 'This email address isn\'t valid.';

  @override
  String get errorUserNotFound =>
      'No AnKi account uses this address. Check it, or create an account.';

  @override
  String get errorTooManyRequests =>
      'Too many tries in a row. Wait a few minutes, then try again.';

  @override
  String get errorUserDisabled =>
      'This account is disabled. Sign in with another one.';

  @override
  String get errorUserMismatch =>
      'That Google account isn\'t the one signed in to AnKi. Pick the right one and try again.';

  @override
  String get errorRequiresRecentLogin =>
      'For your security, sign in again, then try again.';

  @override
  String get errorWrongPassword =>
      'Wrong password. Try again, or ask for a new one.';

  @override
  String get errorInvalidCredentials =>
      'Wrong e-mail or password. Check them, or ask for a new password.';

  @override
  String get errorNetwork =>
      'You\'re offline. Check your connection and try again.';

  @override
  String get errorSignInTimeout =>
      'Signing in is taking too long. Check your connection, then try again.';

  @override
  String get errorUnknown => 'Something went wrong. Try again in a moment.';

  @override
  String get errorGoogleLogin => 'Couldn\'t connect with Google. Try again.';

  @override
  String get errorGoogleAccountInUse =>
      'This Google account is already used by AnKi. Choose another one to save your birthdays.';

  @override
  String get errorSignOut => 'Couldn\'t sign you out. Try again.';

  @override
  String get deleteAccountError =>
      'Couldn\'t delete the account. Check your connection and try again.';

  @override
  String get notificationChannelName => 'Birthdays';

  @override
  String get notificationChannelDescription => 'Daily birthday reminders';

  @override
  String notificationReminderTitle(String fullName) {
    return '🎉 $fullName';
  }

  @override
  String notificationBirthdayBody(String name) {
    return 'It\'s $name\'s birthday today!';
  }

  @override
  String notificationReminderBody(String name, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$name\'s birthday is in $days days.',
      one: '$name\'s birthday is tomorrow.',
    );
    return '$_temp0';
  }

  @override
  String notificationBirthdayTitle(String fullName) {
    return '🎂 $fullName';
  }

  @override
  String get reminders => 'Reminders';

  @override
  String get enableReminders => 'Turn on reminders';

  @override
  String get remindersEnabled => 'Reminders on';

  @override
  String get later => 'Not now';

  @override
  String remindersOfferRestored(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count birthdays are here',
      one: '1 birthday is here',
    );
    return '$_temp0';
  }

  @override
  String remindersOfferTitle(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'A reminder $days days before, then on the day',
      one: 'A reminder the day before, then on the day',
      zero: 'A reminder on the day',
    );
    return '$_temp0';
  }

  @override
  String remindersOfferMessage(String time) {
    return 'At $time, even offline.';
  }

  @override
  String remindersExampleIntro(String date, String time) {
    return 'On $date at $time, you\'ll get:';
  }

  @override
  String get remindersBlockedTitle => 'Allow notifications in settings';

  @override
  String get remindersBlockedMessage =>
      'Your phone blocks them for AnKi. Turn them on in settings, then come back here.';

  @override
  String remindersSchedule(String leads, String time) {
    return '$leads · $time';
  }

  @override
  String get reminderLeadMonthBefore => '30 days before';

  @override
  String get reminderLeadWeekBefore => '7 days before';

  @override
  String get reminderLeadDayBefore => 'The day before';

  @override
  String get reminderLeadSameDay => 'On the day';

  @override
  String get remindersWhen => 'Remind me';

  @override
  String get remindersSameDayAlways => 'You\'re always reminded on the day.';

  @override
  String get remindersTime => 'Reminder time';

  @override
  String get birthdayRemindersDefault => 'As usual';

  @override
  String get birthdayRemindersNone => 'None';

  @override
  String get birthdayRemindersCustom => 'Custom';

  @override
  String get remindersOff => 'Off: AnKi can\'t remind you.';

  @override
  String get remindersOffNotice => 'Reminders are off';

  @override
  String get remindersOffEnable => 'Turn on';

  @override
  String get remindersOffSettings => 'Settings';

  @override
  String get remindersOffHide => 'Hide';

  @override
  String get remindersOffHidden => 'You can still turn them on in Settings';

  @override
  String get remindersBlocked => 'Blocked in your phone\'s settings.';

  @override
  String get scanBook => 'Scan a book';

  @override
  String get shelfSearchHint => 'Search a series';

  @override
  String shelfNoResults(String query) {
    return 'No series matching “$query”';
  }

  @override
  String shelfInbox(int count) {
    return 'To sort ($count)';
  }

  @override
  String get shelfEmptyTitle => 'Your shelf is waiting';

  @override
  String get shelfEmptyMessage =>
      'Scan your books: AnKi keeps track of the last volume of each series and the ones you\'re missing.';

  @override
  String get shelfErrorTitle => 'Shelf unavailable';

  @override
  String get shelfLoading => 'Loading your shelf';

  @override
  String get shelfOffline => 'Offline · dates not refreshed';

  @override
  String get seriesComplete => 'Series complete';

  @override
  String seriesNextOn(int number, String date) {
    return 'Volume $number · $date';
  }

  @override
  String seriesNextReleased(int number) {
    return 'Volume $number out now';
  }

  @override
  String seriesNextUnknown(int number) {
    return 'Volume $number · date unknown';
  }

  @override
  String seriesHoles(String numbers) {
    return 'You\'re missing $numbers';
  }

  @override
  String seriesHolesMore(String numbers, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'You\'re missing $numbers and $count more',
      one: 'You\'re missing $numbers and 1 more',
    );
    return '$_temp0';
  }

  @override
  String numberListLast(String head, String last) {
    return '$head and $last';
  }

  @override
  String a11ySeriesLast(int number) {
    return 'last volume $number';
  }

  @override
  String get a11ySeriesEmpty => 'no volume yet';

  @override
  String a11yNextAnnounced(int number, String date) {
    return 'next volume $number, out on $date';
  }

  @override
  String a11yNextAnnouncedMonth(int number, String month) {
    return 'next volume $number, out in $month';
  }

  @override
  String a11yNextReleased(int number) {
    return 'next volume $number, out now';
  }

  @override
  String a11yNextUnknown(int number) {
    return 'next volume $number, date unknown';
  }

  @override
  String get a11yNextComplete => 'series complete';

  @override
  String a11ySeriesHoles(int count, String numbers) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'you\'re missing volumes $numbers',
      one: 'you\'re missing volume $numbers',
    );
    return '$_temp0';
  }

  @override
  String nextCardReleased(int number) {
    return 'Volume $number is out · you don\'t have it';
  }

  @override
  String nextCardAnnounced(int number, String date) {
    return 'Volume $number · out on $date';
  }

  @override
  String nextCardAnnouncedMonth(int number, String month) {
    return 'Volume $number · out in $month';
  }

  @override
  String nextCardUnknown(int number) {
    return 'Volume $number · date unknown';
  }

  @override
  String get nextSourceBnf => 'according to the BnF';

  @override
  String get nextSourceGoogleBooks => 'according to Google Books';

  @override
  String nextSourceChecked(String source, String date) {
    return '$source · checked $date';
  }

  @override
  String nextSourceEntered(String date) {
    return 'date you entered on $date';
  }

  @override
  String nextSourceNothing(String date) {
    return 'nothing at the BnF · checked $date';
  }

  @override
  String get nextDateAdd => 'Add the date';

  @override
  String get nextDateEdit => 'Change the date';

  @override
  String get nextRefreshError =>
      'Couldn\'t refresh right now. Try again later.';

  @override
  String releaseSheetTitle(int number) {
    return 'Volume $number release';
  }

  @override
  String get releaseSheetHelper =>
      'Seen on a poster or the publisher\'s website, for instance.';

  @override
  String get releaseSheetPick => 'Pick a date';

  @override
  String get releaseSheetExactDay => 'Exact day';

  @override
  String get releaseSheetMonthOnly => 'Month only';

  @override
  String get releaseSheetClear => 'Clear the date';

  @override
  String seriesHoleChip(int number) {
    return 'Volume $number';
  }

  @override
  String get seriesVolumesTitle => 'Your volumes';

  @override
  String seriesVolumeOwned(int number) {
    return 'Volume $number, owned';
  }

  @override
  String seriesVolumeMissing(int number) {
    return 'Volume $number, missing';
  }

  @override
  String get seriesNoVolume => 'No volume of this series yet.';

  @override
  String get seriesMenu => 'Series options';

  @override
  String get seriesRename => 'Rename';

  @override
  String get seriesMerge => 'Merge with another series';

  @override
  String get seriesMarkComplete => 'Mark as complete';

  @override
  String get seriesMarkOngoing => 'Mark as ongoing';

  @override
  String get seriesDelete => 'Delete series';

  @override
  String get seriesRenameTitle => 'Rename series';

  @override
  String get seriesNameLabel => 'Series name';

  @override
  String get seriesNameRequired => 'Give the series a name';

  @override
  String seriesMergeTitle(String name) {
    return 'Merge $name with…';
  }

  @override
  String get seriesMergeHint =>
      'Its volumes join the series you pick, which keeps its name.';

  @override
  String seriesMerged(String source, String target) {
    return '$source merged into $target';
  }

  @override
  String seriesMarkedComplete(String name) {
    return '$name marked complete';
  }

  @override
  String seriesMarkedOngoing(String name) {
    return '$name ongoing again';
  }

  @override
  String seriesDeleted(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$name deleted, with its $count volumes',
      one: '$name deleted, with its volume',
      zero: '$name deleted',
    );
    return '$_temp0';
  }

  @override
  String get seriesMissingTitle => 'Series not found';

  @override
  String get seriesMissingMessage =>
      'It may have been deleted or merged into another one.';

  @override
  String get seriesBackToShelf => 'Back to the shelf';

  @override
  String get seriesErrorTitle => 'Series unavailable';

  @override
  String get shelfWriteError =>
      'The change couldn\'t be saved. Check your connection and try again.';

  @override
  String volumeIsbn(String isbn) {
    return 'ISBN $isbn';
  }

  @override
  String volumePublished(String date) {
    return 'Published on $date';
  }

  @override
  String volumePublishedIn(String period) {
    return 'Published in $period';
  }

  @override
  String volumeInSeries(String series, int number) {
    return '$series · volume $number';
  }

  @override
  String get volumePending => 'Details to complete';

  @override
  String get volumeNotFound => 'Not in the catalogues';

  @override
  String get volumeClassify => 'Change series or number';

  @override
  String get volumeSort => 'Sort';

  @override
  String get volumeRemove => 'Remove from collection';

  @override
  String volumeRemoved(String title) {
    return '$title removed from your collection';
  }

  @override
  String get classifyTitle => 'Sort this volume';

  @override
  String get classifySearchLabel => 'Search or create a series';

  @override
  String get classifyNoSeries => 'No series yet: type its name to create it.';

  @override
  String classifyCreate(String name) {
    return 'Create “$name”';
  }

  @override
  String classifySeriesLast(int number) {
    return 'Last volume $number';
  }

  @override
  String get classifySeriesEmpty => 'No volumes yet';

  @override
  String get classifyNumberLabel => 'Volume number';

  @override
  String classifyNumberError(int max) {
    return 'A number between 0 and $max';
  }

  @override
  String get classifySave => 'Shelve';

  @override
  String get inboxEmptyTitle => 'Everything is sorted';

  @override
  String get inboxEmptyMessage => 'Every volume has found its series.';

  @override
  String get scanHint => 'Point at the barcode on the back of the book';

  @override
  String get cameraDeniedTitle => 'AnKi can\'t use the camera';

  @override
  String get cameraDeniedMessage =>
      'Allow the camera to scan your books\' barcodes. If it stays blocked, open the app settings.';

  @override
  String get cameraAllow => 'Allow the camera';

  @override
  String get cameraUnavailableTitle => 'Camera unavailable';

  @override
  String get cameraUnavailableMessage =>
      'The camera couldn\'t start. Close other apps using it and try again.';

  @override
  String seriesVolumeOwnedEditions(int number, int count) {
    return 'Volume $number, owned in $count editions';
  }

  @override
  String volumeEditionsTitle(int number) {
    return 'Volume $number: which edition?';
  }

  @override
  String a11ySeriesHolesMore(String numbers, int count) {
    return 'you\'re missing volumes $numbers and $count more';
  }

  @override
  String burstAdded(String series, int number) {
    return '$series · vol. $number';
  }

  @override
  String burstPending(String isbn) {
    return 'ISBN $isbn · details to come';
  }

  @override
  String burstSearching(String isbn) {
    return 'ISBN $isbn · looking up…';
  }

  @override
  String burstUnclassified(String title) {
    return '$title · to sort';
  }

  @override
  String get burstNotFound => 'Not found · Sort it';

  @override
  String previousVolumesRange(int first, int last) {
    return 'I also have volumes $first to $last';
  }

  @override
  String previousVolumesMissing(int count, int number) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'I also have the $count missing volumes',
      one: 'I also have volume $number',
    );
    return '$_temp0';
  }

  @override
  String previousVolumesAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count volumes added · fetching details',
      one: '$count volume added · fetching details',
    );
    return '$_temp0';
  }

  @override
  String burstAlreadyOwned(String volume) {
    return 'Already in your collection · $volume';
  }

  @override
  String burstCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count volumes added',
      one: '1 volume added',
    );
    return '$_temp0';
  }

  @override
  String get scanDone => 'Done';

  @override
  String get torchOn => 'Turn on the torch';

  @override
  String get torchOff => 'Turn off the torch';

  @override
  String get isbnEntryTitle => 'Type an ISBN';

  @override
  String get isbnEntryLabel => 'ISBN';

  @override
  String get isbnEntryHint => '978-2-344-05956-2';

  @override
  String get isbnEntryHelper => '10 or 13 digits, on the back near the barcode';

  @override
  String get isbnEntryEmpty => 'Enter the book\'s ISBN';

  @override
  String get isbnEntryInvalid => 'This ISBN doesn\'t exist: check the digits';

  @override
  String get addSeriesTitle => 'Add a series';

  @override
  String get addSeriesByHand => 'Add a series by hand';

  @override
  String addSeriesJoins(String name) {
    return 'Added to your series “$name”';
  }

  @override
  String get addSeriesVolumesLabel => 'I own volumes';

  @override
  String get addSeriesVolumesHint => '1-12, 15';

  @override
  String get addSeriesVolumesHelper =>
      'Numbers and ranges, separated by commas';

  @override
  String addSeriesPreviewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count volumes',
      one: '1 volume',
    );
    return '$_temp0';
  }

  @override
  String get addSeriesPreviewAllOwned => 'Already all on your shelf';

  @override
  String get addSeriesComplete => 'Series finished';

  @override
  String get addSeriesCompleteHint => 'No more volumes will come out';

  @override
  String get rangesEmpty => 'Enter at least one volume';

  @override
  String get rangesMalformed => 'Numbers and ranges, like 1-12, 15';

  @override
  String get rangesInverted => 'A range goes from low to high: 1-12';

  @override
  String rangesTooLarge(int max) {
    return 'A number up to $max';
  }

  @override
  String get quickAddLabel => 'Who, and when?';

  @override
  String get quickAddHelper =>
      'The name then the date, like “Leah March 12”. The year is optional. Paste a list to add several people, one per line.';

  @override
  String get quickAddNeedsDate => 'Add the date, like “March 12”';

  @override
  String get quickAddNeedsName => 'Add the name, before or after the date';

  @override
  String quickAddKnown(String name) {
    return '$name is already in your birthdays on this date';
  }

  @override
  String get quickAddGroups => 'Groups · optional';

  @override
  String get quickAddContinue => 'Add and continue';

  @override
  String quickAddAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add all $count',
      one: 'Add 1 person',
    );
    return '$_temp0';
  }

  @override
  String quickAddBatchTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people to add',
      one: '1 person to add',
      zero: 'Nobody to add',
    );
    return '$_temp0';
  }

  @override
  String get quickAddBatchKnown => 'already in your birthdays';

  @override
  String get quickAddBatchNoDate => 'no date';

  @override
  String get quickAddBatchNoName => 'no name';

  @override
  String get quickAddBatchBadDate => 'impossible date';

  @override
  String get addModeForm => 'Form';

  @override
  String get addModeLine => 'One line';

  @override
  String wishSuggestionShort(String name, String variant) {
    String _temp0 = intl.Intl.selectLogic(variant, {
      'a': 'Happy birthday $name! 🎂',
      'b': 'Wishing you a wonderful birthday, $name! 🎉',
      'other': 'Have a lovely birthday, $name!',
    });
    return '$_temp0';
  }

  @override
  String wishSuggestionWarm(String name, String style) {
    String _temp0 = intl.Intl.selectLogic(style, {
      'familyA': 'Happy birthday $name! Sending you lots of love',
      'familyB': 'Happy birthday $name! So much love for the year ahead 🎂',
      'familyC': 'Happy birthday $name! Thinking of you today',
      'friendsA':
          'Happy birthday $name! Hope this year brings you everything you wish for',
      'friendsB': 'Happy birthday $name! Enjoy every minute of your day 🎉',
      'friendsC': 'Happy birthday $name! Here\'s to a year full of good things',
      'workA': 'Happy birthday $name! Have a great day and a great year ahead',
      'workB': 'Happy birthday $name! All the best for the year ahead',
      'workC': 'Wishing $name a very happy birthday and an excellent year!',
      'otherA': 'Happy birthday $name! Hope your day is as great as you are',
      'otherB': 'Happy birthday $name! Enjoy your day',
      'other': 'Happy birthday $name! Lots of good things for the year ahead',
    });
    return '$_temp0';
  }

  @override
  String wishSuggestionLight(String name, String style) {
    String _temp0 = intl.Intl.selectLogic(style, {
      'familyA':
          'Happy birthday $name! One more candle, and as charming as ever 🎂',
      'familyB': 'Happy birthday $name! Save me a slice of cake 🎂',
      'familyC': 'Happy birthday $name! Have a wonderful party 🎉',
      'friendsA': 'Happy birthday $name! Another candle, same great style 🎂',
      'friendsB': 'Happy birthday $name! Tonight we toast to you 🥂',
      'friendsC': 'Happy birthday $name! A year older, but who\'s counting? 🎉',
      'otherA': 'Happy birthday $name! Have a wonderful party 🎉',
      'otherB': 'Happy birthday $name! Save me a slice of cake 🎂',
      'other': 'Happy birthday $name! Another candle, same great style 🎂',
    });
    return '$_temp0';
  }

  @override
  String wishSuggestionMilestone(String name, String milestone, int age) {
    String _temp0 = intl.Intl.selectLogic(milestone, {
      'first': 'Happy first birthday, $name! 🎂',
      'adult': 'Happy birthday $name! 18, what a milestone 🎉',
      'other': 'Happy birthday $name! $age is worth celebrating 🎉',
    });
    return '$_temp0';
  }

  @override
  String wishSuggestionMilestoneWork(String name, int age) {
    return 'Happy birthday $name, and congratulations on turning $age!';
  }

  @override
  String wishSuggestionBelatedShort(String name, String variant) {
    String _temp0 = intl.Intl.selectLogic(variant, {
      'a': 'Happy belated birthday, $name! 🎂',
      'b': 'A little late, but happy birthday $name!',
      'other': 'Belated birthday wishes, $name! 🎉',
    });
    return '$_temp0';
  }

  @override
  String wishSuggestionBelatedWarm(String name, String style) {
    String _temp0 = intl.Intl.selectLogic(style, {
      'workA': 'Happy belated birthday, $name! I hope the day was a great one',
      'workB': 'A day late, but all the best: happy birthday $name!',
      'workC': 'Belated birthday wishes, $name, and an excellent year ahead!',
      'otherA': 'Happy belated birthday, $name! I hope your day was wonderful',
      'otherB': 'A day late, but my wishes still stand: happy birthday $name!',
      'other': 'Happy birthday $name! Thinking of you, even a day late',
    });
    return '$_temp0';
  }

  @override
  String wishSuggestionBelatedLight(String name, String variant) {
    String _temp0 = intl.Intl.selectLogic(variant, {
      'a': 'Keeping the party going one more day: happy birthday $name! 🎉',
      'b': 'Cake is still good the next day: happy birthday $name! 🎂',
      'other': 'Better late than never: happy birthday $name! 🎉',
    });
    return '$_temp0';
  }

  @override
  String get wishMessageSuggestedCaption =>
      'Suggested by AnKi, changes every year';

  @override
  String get wishOtherMessages => 'Other messages';

  @override
  String get wishChooseAnother => 'Choose another message';

  @override
  String wishWriteOwn(String name) {
    return 'Write a message for $name';
  }

  @override
  String belatedHadAge(int age) {
    String _temp0 = intl.Intl.pluralLogic(
      age,
      locale: localeName,
      other: 'turned $age',
      one: 'turned $age',
    );
    return '$_temp0';
  }

  @override
  String get personRemindersNone => 'No reminders';

  @override
  String personWishRemoveYear(int year) {
    return 'Remove the $year wish';
  }

  @override
  String wishMessageOwnCaption(String date) {
    return 'Your message for $date';
  }

  @override
  String shortcutWish(String name) {
    return 'Wish $name';
  }

  @override
  String get contactLinkAction => 'Link to a contact';

  @override
  String get contactLinkPrivacy =>
      'Pick a number, or let AnKi look for this name in your contacts. The number stays on this phone.';

  @override
  String get contactLinkOnThisPhone => 'Number kept on this phone';

  @override
  String get contactLinkMenu => 'Contact options';

  @override
  String get contactLinkChange => 'Change contact';

  @override
  String get contactLinkRemove => 'Unlink';

  @override
  String get contactLinkRemoved =>
      'Contact unlinked: number erased from this phone.';

  @override
  String get contactCall => 'Call';

  @override
  String get contactMessage => 'Message';

  @override
  String get contactLinkPickerUnavailable =>
      'Couldn\'t open your contacts. Try again.';

  @override
  String get contactLinkStorageFailed =>
      'Couldn\'t update this link on this phone. Try again.';

  @override
  String get contactAppUnavailable => 'No app on this phone to call or text.';

  @override
  String get contactSms => 'SMS';

  @override
  String get contactWhatsApp => 'WhatsApp';

  @override
  String get contactWishThrough => 'Send wishes by';

  @override
  String get contactLinkByName => 'Link automatically';

  @override
  String get contactLinkAccessDenied =>
      'AnKi can\'t access your contacts. Pick the number yourself, or allow access in settings.';

  @override
  String get contactLinkNoMatch =>
      'No clear match for this name. Pick the number yourself.';

  @override
  String get wishSendWith => 'Send with';

  @override
  String birthdayAddedLinked(String name) {
    return '$name added to your birthdays, with your contact\'s number';
  }

  @override
  String get wishOtherApp => 'Other app';

  @override
  String get shelfToBuyTitle => 'Out now · not on your shelf yet';

  @override
  String shelfVolumeOf(String series, int number) {
    return '$series · volume $number';
  }

  @override
  String get shelfReleased => 'Out now';

  @override
  String get shelfToBuyLess => 'Show less';

  @override
  String get shelfBought => 'Bought';

  @override
  String a11yShelfBought(String series, int number) {
    return 'Mark $series volume $number as bought';
  }

  @override
  String get shelfUpcomingTitle => 'Coming soon';

  @override
  String shelfReleaseIn(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days days',
      one: 'tomorrow',
      zero: 'today',
    );
    return '$_temp0';
  }

  @override
  String a11yShelfRelease(String series, int number, String date, String when) {
    return '$series, volume $number, out on $date, $when';
  }

  @override
  String a11yShelfReleaseMonth(String series, int number, String month) {
    return '$series, volume $number, out in $month';
  }

  @override
  String shelfSeriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count series, A to Z',
      one: '1 series, A to Z',
    );
    return '$_temp0';
  }

  @override
  String a11yShelfInbox(int count, String titles) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count volumes',
      one: '1 volume',
    );
    return 'To sort, $_temp0: $titles';
  }

  @override
  String shelfInboxTitles(String titles, int more) {
    String _temp0 = intl.Intl.pluralLogic(
      more,
      locale: localeName,
      other: '$titles and $more more',
      one: '$titles and 1 more',
      zero: '$titles',
    );
    return '$_temp0';
  }

  @override
  String shelfToBuyMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show $count more volumes',
      one: 'Show 1 more volume',
    );
    return '$_temp0';
  }

  @override
  String get seriesLastVolumeCaption => 'last volume';

  @override
  String seriesOwnedOf(int owned, int last) {
    String _temp0 = intl.Intl.pluralLogic(
      last,
      locale: localeName,
      other: '$owned of $last volumes',
      one: '$owned of 1 volume',
    );
    return '$_temp0';
  }

  @override
  String nextCardHeading(int number) {
    return 'Next · volume $number';
  }

  @override
  String nextCardOut(int number) {
    return 'Volume $number is out';
  }

  @override
  String get seriesBought => 'I bought it';

  @override
  String a11ySeriesBought(int number) {
    return 'I bought volume $number';
  }

  @override
  String seriesHaveHoles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'I have them',
      one: 'I have it',
    );
    return '$_temp0';
  }

  @override
  String a11ySeriesHaveHoles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'I have the $count missing volumes',
      one: 'I have the missing volume',
    );
    return '$_temp0';
  }

  @override
  String get a11ySpineAddHint => 'mark as bought';

  @override
  String get a11yHolesShowHint => 'show on the shelf';

  @override
  String get burstSessionTitle => 'This session';

  @override
  String burstGroupLine(int count, String numbers) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count · volumes $numbers',
      one: '+1 · volume $numbers',
    );
    return '$_temp0';
  }

  @override
  String a11yBurstGroup(String series, int count, String numbers) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count volumes added',
      one: '1 volume added',
    );
    return '$series, $_temp0: $numbers';
  }

  @override
  String burstRemove(String title) {
    return 'Remove $title';
  }

  @override
  String get burstEmpty => 'Scanned volumes land here, grouped by series.';

  @override
  String burstGroupRemoved(String series, int count, String numbers) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'volumes $numbers removed',
      one: 'volume $numbers removed',
    );
    return '$series, $_temp0 from the collection';
  }

  @override
  String a11yBurstRemoveGroup(String series, int count, String numbers) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove volumes $numbers of $series',
      one: 'Remove volume $numbers of $series',
    );
    return '$_temp0';
  }

  @override
  String get inboxIntro =>
      'AnKi suggests where each one goes: one tap is enough.';

  @override
  String inboxPlaceIn(String series, int number) {
    return 'File in $series · vol. $number';
  }

  @override
  String inboxAlreadyOwned(String series, int number) {
    return 'Volume $number already in $series';
  }

  @override
  String a11yInboxAlreadyOwned(String series, int number) {
    return 'Volume $number already in $series, choose where to file this one';
  }

  @override
  String get classifyDuplicateHint =>
      'You already own this volume, it will count as a second copy.';

  @override
  String a11yInboxPlaceIn(String series, int number) {
    return 'File in $series, volume $number';
  }

  @override
  String inboxCreateSeries(String series, int number) {
    String _temp0 = intl.Intl.pluralLogic(
      number,
      locale: localeName,
      other: 'Create “$series” · vol. $number',
      one: 'Create “$series”',
    );
    return '$_temp0';
  }

  @override
  String a11yInboxCreateSeries(String series, int number) {
    return 'Create the series $series, volume $number';
  }

  @override
  String get inboxOtherSeries => 'Another series';

  @override
  String inboxPlaced(String series, int number) {
    return 'Filed in $series · volume $number';
  }

  @override
  String get inboxSeeSeries => 'View';

  @override
  String get moduleFinances => 'Finances';

  @override
  String get moduleFinancesDescription =>
      'Your spending and income, month by month, encrypted on this phone';

  @override
  String get moduleRequiresAccount => 'Available with an account';

  @override
  String get financeUnlockReason => 'Unlock Finances';

  @override
  String get financeLockedTitle => 'Finances is locked';

  @override
  String get financeLockedMessage =>
      'Your operations stay encrypted. Open with your fingerprint or your phone\'s code.';

  @override
  String get financeNoScreenLockTitle => 'Secure your phone first';

  @override
  String get financeNoScreenLockMessage =>
      'Finances opens with your phone\'s screen lock. Add a code, a pattern or a fingerprint in its settings, then come back here.';

  @override
  String get financeNoScreenLockDone => 'Done';

  @override
  String get financeLock => 'Lock';

  @override
  String get financeImport => 'Import a statement';

  @override
  String get financeFirstTitle => 'Your spending, month by month';

  @override
  String get financeFirstMessage =>
      'Import the CSV statement of your BoursoBank account: AnKi sorts your operations by category and encrypts them on this phone.';

  @override
  String get financeFirstHelp =>
      'In the BoursoBank app, export your current account\'s operations as CSV, then pick the file here.';

  @override
  String get financeForeignTitle => 'Operations encrypted on another phone';

  @override
  String get financeForeignMessage =>
      'They only open with that phone\'s key, or the one from before a reinstall. Erase them to import your statements here.';

  @override
  String get financeStartOver => 'Erase and start over';

  @override
  String get financeStartOverTitle => 'Erase these operations?';

  @override
  String get financeStartOverMessage =>
      'They\'ll disappear from your account, for the other phone too. Your statements remain available in the BoursoBank app.';

  @override
  String financeUnreadableMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months encrypted on another phone, unreadable here',
      one: '1 month encrypted on another phone, unreadable here',
    );
    return '$_temp0';
  }

  @override
  String get financeErrorTitle => 'Finances unavailable';

  @override
  String get financePreviousMonth => 'Previous month';

  @override
  String get financeNextMonth => 'Next month';

  @override
  String get financeSpent => 'Spent';

  @override
  String get financeIncome => 'Income';

  @override
  String get financeBalance => 'Month\'s balance';

  @override
  String financeComparedToDate(String amount, String month) {
    return '$amount by the same date in $month';
  }

  @override
  String financeComparedMonth(String amount, String month) {
    return '$amount in $month';
  }

  @override
  String financeLastImport(String date) {
    return 'Last import on $date';
  }

  @override
  String get financeByCategory => 'By category';

  @override
  String get financeExcluded => 'Outside the budget';

  @override
  String financeCategorySemantics(String category, String amount, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count operations',
      one: '1 operation',
    );
    return '$category, $amount, $_temp0';
  }

  @override
  String get financeUncategorized => 'To categorize';

  @override
  String get financeUnlabelledOperation => 'Unlabelled operation';

  @override
  String get financeOperations => 'Operations';

  @override
  String get financeShowAllCategories => 'All categories';

  @override
  String get financeNoOperationInCategory =>
      'No operation in this category this month.';

  @override
  String get financeLoading => 'Loading your finances';

  @override
  String get financeOperationCategory => 'Category';

  @override
  String get financeNewCategory => 'New category';

  @override
  String get financeAddCategory => 'Add the category';

  @override
  String financeApplyToLabel(String label) {
    return 'All “$label” operations';
  }

  @override
  String get financeApplyToLabelDetail =>
      'Those already imported and the next ones';

  @override
  String financeCounted(String category) {
    return 'Count “$category” in the budget';
  }

  @override
  String get financeCountedDetail =>
      'Turn it off for transfers to your own accounts';

  @override
  String get financeImported => 'Statement imported';

  @override
  String financeImportAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new operations',
      one: '1 new operation',
      zero: 'No new operation: this statement was already imported.',
    );
    return '$_temp0';
  }

  @override
  String financeImportKnown(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count already known, left as they were',
      one: '1 already known, left as it was',
    );
    return '$_temp0';
  }

  @override
  String financeImportUncategorized(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count to categorize',
      one: '1 to categorize',
    );
    return '$_temp0';
  }

  @override
  String financeImportTooOld(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count older than 24 months, skipped',
      one: '1 older than 24 months, skipped',
    );
    return '$_temp0';
  }

  @override
  String financeImportSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unreadable lines, skipped',
      one: '1 unreadable line, skipped',
    );
    return '$_temp0';
  }

  @override
  String get financeImportFileNote =>
      'The file stays unencrypted in your downloads: delete it from the Files app.';

  @override
  String get financeImportDone => 'See the month';

  @override
  String get financeErrorUnknownFormat =>
      'This file isn\'t a BoursoBank statement AnKi knows. Export your account\'s operations as CSV, then try again.';

  @override
  String get financeErrorEmptyStatement =>
      'This statement holds no readable operation.';

  @override
  String get financeErrorFileTooLarge =>
      'This file is too large for a statement (5 MB at most).';

  @override
  String get financeErrorUnreadableFile =>
      'This file couldn\'t be read. Try again, or export it again.';

  @override
  String get financeErrorForeignData =>
      'Operations encrypted on another phone are already there: erase them before importing here.';

  @override
  String get financeErrorUndecryptable =>
      'This data doesn\'t open on this phone.';

  @override
  String get financeErrorKeyStorage =>
      'The phone\'s secure storage isn\'t responding. Restart AnKi, then try again; if it still doesn\'t, erase and start over.';

  @override
  String get financeErrorStorage =>
      'The change couldn\'t be saved. Check your connection and try again.';

  @override
  String get financeErrorFirstImportOffline =>
      'The first import needs a connection: AnKi first checks that no Finances data already exists on your account. Check your connection and try again.';

  @override
  String get ideasTitle => 'Gift ideas';

  @override
  String ideasEmpty(String name) {
    return 'Jot down what $name would love, all year round.';
  }

  @override
  String get ideaAdd => 'Add an idea';

  @override
  String get ideaFieldHint => 'An idea or a link';

  @override
  String get ideaAdded => 'Idea added';

  @override
  String ideaTooLong(int max) {
    return '$max characters at most, link excluded';
  }

  @override
  String get ideaOpenLink => 'Open link';

  @override
  String ideasGiven(int count) {
    return 'Already given ($count)';
  }

  @override
  String ideaSheetTitle(String name) {
    return 'Idea for $name';
  }

  @override
  String get ideaField => 'Idea';

  @override
  String get ideaMarkGiven => 'Mark as given';

  @override
  String get ideaUnmarkGiven => 'Back to ideas';

  @override
  String get ideaMarkedGiven => 'Marked as given';

  @override
  String get ideaDeleted => 'Idea deleted';

  @override
  String get ideaLinkUnavailable => 'Couldn\'t open this link';

  @override
  String get ideasUnavailable => 'Ideas unavailable right now';

  @override
  String get errorSavingIdea =>
      'The idea couldn\'t be saved. Check your connection and try again.';

  @override
  String ideasHeroCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ideas',
      one: '$count idea',
    );
    return '$_temp0';
  }

  @override
  String get ideasHeroNone => 'A gift idea?';

  @override
  String ideasHeroCountSpoken(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gift ideas for $name',
      one: '$count gift idea for $name',
    );
    return '$_temp0';
  }

  @override
  String ideasHeroNoneSpoken(String name) {
    return 'Note a gift idea for $name';
  }
}
