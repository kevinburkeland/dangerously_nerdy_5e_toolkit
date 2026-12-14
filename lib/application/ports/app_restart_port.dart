/// Port for restarting the application after a full local data wipe so no
/// in-memory caches or static libraries retain deleted data.
abstract interface class AppRestartPort {
  void restart();
}
