class AppConstants {
  AppConstants._();

  // App Info
  static const String appName = 'PapiKost';
  static const String appVersion = '1.0.0';

  // User Roles
  static const String roleRenter = 'RENTER';
  static const String roleOwner = 'OWNER';
  static const String roleAdmin = 'ADMIN';

  // Pagination
  static const int defaultPageSize = 10;

  // Ticket Status
  static const String ticketStatusPending = 'PENDING';
  static const String ticketStatusInProgress = 'IN_PROGRESS';
  static const String ticketStatusDone = 'DONE';

  // Reservation Status
  static const String reservationStatusPending = 'PENDING';
  static const String reservationStatusApproved = 'APPROVED';
  static const String reservationStatusRejected = 'REJECTED';

  // Split Bill
  static const int minSplitMembers = 2;
  static const int maxSplitMembers = 4;
}
