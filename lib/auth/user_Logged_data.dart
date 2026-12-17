import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive_flutter/hive_flutter.dart';

class HiveService {
  static const String _boxName = 'userBox';

  /// Initialize Hive (Call this in `main.dart`)
  static Future<void> initHive() async {
    await Hive.initFlutter();
    await Hive.openBox(_boxName);
  }

  /// Store user data (UUID & profile fields)
  Future<void> storeUserData(DocumentSnapshot user, String id) async {
    final box = Hive.box(_boxName);
    final userData = user.data() as Map<String, dynamic>? ?? {};

    final friendsList = userData['friends'];
    final friendsStringList = friendsList is List
        ? friendsList.map((item) => item.toString()).toList()
        : <String>[];

    await box.put('uuid', id);
    await box.put('email', userData['email']?.toString() ?? '');
    await box.put('name', userData['name']?.toString() ?? '');
    await box.put('phoneNumber', userData['phoneNumber']?.toString() ?? '');
    await box.put('friendsNumber', friendsStringList);
    await box.put('plan', userData['plan']?.toString() ?? 'default');
  }

  Future<void> clearUserData() async {
    final box = Hive.box(_boxName);
    await box.delete('uuid');
    await box.delete('email');
    await box.delete('name');
    await box.delete('phoneNumber');
    await box.delete('friendsNumber');
    await box.delete('plan');
  }

  String getUserUuid() {
    final box = Hive.box(_boxName);
    return box.get('uuid', defaultValue: '')?.toString() ?? '';
  }

  String getName() {
    final box = Hive.box(_boxName);
    return box.get('name', defaultValue: '')?.toString() ?? '';
  }

  String getUserEmail() {
    final box = Hive.box(_boxName);
    return box.get('email', defaultValue: '')?.toString() ?? '';
  }

  String getPhoneNumber() {
    final box = Hive.box(_boxName);
    return box.get('phoneNumber', defaultValue: '')?.toString() ?? '';
  }

  List<String> getFriendsList() {
    final box = Hive.box(_boxName);
    final friends = box.get('friendsNumber', defaultValue: <String>[]);

    if (friends is List) {
      return friends.map((item) => item.toString()).toList();
    } else if (friends is String) {
      return friends
          .replaceAll(RegExp(r'[\[\]\s]'), '')
          .split(',')
          .where((s) => s.isNotEmpty)
          .toList();
    }

    return <String>[];
  }

  int getFriendsListCount() {
    return getFriendsList().length;
  }

  Future<void> addFriendToList(String friendID) async {
    if (friendID.isEmpty) return;

    final box = Hive.box(_boxName);
    final friendsList = getFriendsList();

    if (!friendsList.contains(friendID)) {
      friendsList.add(friendID);
      await box.put('friendsNumber', friendsList);
    }
  }

  Future<void> removeFriendToList(String friendID) async {
    final box = Hive.box(_boxName);
    final friendsList = getFriendsList();

    if (friendsList.contains(friendID)) {
      friendsList.remove(friendID);
      await box.put('friendsNumber', friendsList);
    }
  }

  String getUsersPlan() {
    final box = Hive.box(_boxName);
    return box.get('plan', defaultValue: 'default')?.toString() ?? 'default';
  }
}
