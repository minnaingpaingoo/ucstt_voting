import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// dart:io and path_provider are only available on non-web platforms
// ignore: uri_does_not_exist
import '_sync_io_stub.dart'
    if (dart.library.io) '_sync_io_impl.dart';

class SyncService {
  static const String keyCategories       = 'local_categories_data';
  static const String keySelectionsPrefix  = 'local_selections_data_';
  static const String keyPreviousWinners   = 'local_previous_winners_data';
  static const String keyCurrentWinners    = 'local_current_winners_data';
  static const String keyClasses           = 'local_classes_data';
  static const String keyTerms             = 'local_terms_data';
  static const String keyVotedList         = 'local_voted_list_data';
  static const String keyRound2VotedList   = 'local_round2_voted_list_data';

  Future<void> syncData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // ── 0. Clear stale cache before writing fresh data ─────────────────────
      // Read the old category list so we can delete each category's selection key.
      final oldCatsJson = prefs.getString(keyCategories);
      if (oldCatsJson != null) {
        try {
          final oldCats =
              (jsonDecode(oldCatsJson) as List).cast<Map<String, dynamic>>();
          for (final cat in oldCats) {
            final id = cat['Id'] as String?;
            if (id != null) {
              await prefs.remove('$keySelectionsPrefix$id');
            }
          }
        } catch (_) {}
      }
      // Clear the top-level keys — they will be fully rewritten below
      await prefs.remove(keyCategories);
      await prefs.remove(keyPreviousWinners);
      await prefs.remove(keyCurrentWinners);
      await prefs.remove(keyClasses);
      await prefs.remove(keyTerms);
      // ───────────────────────────────────────────────────────────────────────

      // 1. Fetch Categories ordered by code
      final categorySnapshot = await FirebaseFirestore.instance
          .collection('Categories')
          .orderBy('CategoryCode')
          .get();

      List<Map<String, dynamic>> categoriesList = [];

      for (var doc in categorySnapshot.docs) {
        final categoryData = {
          'Id':   doc.id,
          'Name': doc['CategoryName'],
          'Code': (doc.data())['CategoryCode'] ?? '',
        };
        categoriesList.add(categoryData);

        // 2. Fetch Selections for each Category
        final selectionSnapshot = await FirebaseFirestore.instance
            .collection('Categories')
            .doc(doc.id)
            .collection('Selections')
            .orderBy('Code')
            .get();

        List<Map<String, dynamic>> selectionsList = [];

        for (var selectionDoc in selectionSnapshot.docs) {
          final sData = selectionDoc.data();
          String imageUrl = sData['Image'] ?? '';
          String storedImage = '';

          // 3. On web: store the URL directly (no local file system).
          //    On mobile/desktop: download and cache locally.
          if (imageUrl.isNotEmpty) {
            if (kIsWeb) {
              storedImage = imageUrl; // Just keep the Cloudinary URL on web
            } else {
              storedImage = await downloadAndSaveImage(imageUrl, selectionDoc.id);
            }
          }

          selectionsList.add({
            'Id': selectionDoc.id,
            'Name': sData['Name'] ?? '',
            'Code': sData['Code'] ?? '',
            'Image': storedImage,
            'Details': sData['Details'] ?? '',
            'isVisible': sData['isVisible'] ?? true,
          });
        }

        // Save Selections for this Category to SharedPreferences
        await prefs.setString(
            '$keySelectionsPrefix${doc.id}', jsonEncode(selectionsList));
      }

      // Save Categories to SharedPreferences
      await prefs.setString(keyCategories, jsonEncode(categoriesList));

      // 4. Sync Previous Winners
      await syncPreviousWinners(prefs);

      // 5. Sync This Year's Winners
      await syncCurrentWinners(prefs);

      // 6. Sync Classes (used in Register dropdown)
      await syncClasses(prefs);

      // 7. Sync Terms & Conditions
      await syncTerms(prefs);

      debugPrint("Data sync completed successfully.");
    } catch (e) {
      debugPrint("Error during syncData: $e");
    }
  }

  /// Fetches all documents from the `PreviousWinners` Firestore collection,
  /// downloads their images locally, and caches the list in SharedPreferences.
  Future<void> syncPreviousWinners([SharedPreferences? existingPrefs]) async {
    try {
      final prefs = existingPrefs ?? await SharedPreferences.getInstance();

      final snapshot = await FirebaseFirestore.instance
          .collection('PreviousWinners')
          .get();

      final List<Map<String, dynamic>> winners = [];

      for (final doc in snapshot.docs) {
        final data = doc.data();
        final String imageUrl = (data['Image'] as String?) ?? '';
        String storedImage = '';

        if (imageUrl.isNotEmpty) {
          if (kIsWeb) {
            storedImage = imageUrl;
          } else {
            storedImage = await downloadAndSaveImage(
                imageUrl, 'prevwinner_${doc.id}');
          }
        }

        winners.add({
          'role':         doc.id,
          'Name':         (data['Name']         as String?) ?? '',
          'CategoryName': (data['CategoryName'] as String?) ?? '',
          'Image':        storedImage,
        });
      }

      await prefs.setString(keyPreviousWinners, jsonEncode(winners));
      debugPrint('Previous winners synced: ${winners.length} records.');
    } catch (e) {
      debugPrint('Error syncing previous winners: $e');
    }
  }
  /// Fetches Settings/WinnerTitles and each Winners/{title} doc,
  /// downloads winner images, and caches everything in SharedPreferences.
  Future<void> syncCurrentWinners([SharedPreferences? existingPrefs]) async {
    try {
      final prefs = existingPrefs ?? await SharedPreferences.getInstance();

      // 1. Read the configured title list
      final titlesSnap = await FirebaseFirestore.instance
          .collection('Settings')
          .doc('WinnerTitles')
          .get();
      final titles = titlesSnap.exists
          ? List<String>.from(titlesSnap.data()?['titles'] ?? [])
          : <String>['King', 'Queen', 'Prince', 'Princess'];

      // 2. Fetch each Winners/{title} document
      final List<Map<String, dynamic>> winners = [];
      for (final title in titles) {
        final doc = await FirebaseFirestore.instance
            .collection('Winners')
            .doc(title)
            .get();

        String name = '';
        String storedImage = '';

        if (doc.exists) {
          name = (doc['Name'] as String?) ?? '';
          final imageUrl = (doc['Image'] as String?) ?? '';

          if (imageUrl.isNotEmpty) {
            if (kIsWeb) {
              storedImage = imageUrl;
            } else {
              storedImage = await downloadAndSaveImage(
                  imageUrl, 'winner_${title.toLowerCase()}');
            }
          }
        }

        winners.add({
          'title': title,
          'name': name,
          'image': storedImage,
        });
      }

      await prefs.setString(keyCurrentWinners, jsonEncode(winners));
      debugPrint('Current winners synced: ${winners.length} records.');
    } catch (e) {
      debugPrint('Error syncing current winners: $e');
    }
  }

  // ── Classes ───────────────────────────────────────────────────────────────────

  /// Fetches the Classes collection (ordered by ClassCode) and caches
  /// each entry as { Id, Code, Name, AcademicYear, MajorName }.
  Future<void> syncClasses(SharedPreferences prefs) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('Classes')
          .orderBy('ClassCode')
          .get();

      final List<Map<String, dynamic>> classList = snapshot.docs.map((doc) {
        final d = doc.data();
        return {
          'Id':           doc.id,
          'Code':         d['ClassCode']    ?? '',
          'Name':         d['ClassName']    ?? '',
          'AcademicYear': d['AcademicYear'] ?? '',
          'MajorName':    d['MajorName']    ?? '',
        };
      }).toList();

      await prefs.setString(keyClasses, jsonEncode(classList));
      debugPrint('Classes synced: ${classList.length} records.');
    } catch (e) {
      debugPrint('Error syncing classes: $e');
    }
  }

  // ── Terms & Conditions ────────────────────────────────────────────────────────

  /// Fetches Terms & Conditions from Firestore (AppSettings/terms) and
  /// caches the result in SharedPreferences as a JSON string.
  Future<void> syncTerms([SharedPreferences? existingPrefs]) async {
    try {
      final prefs = existingPrefs ?? await SharedPreferences.getInstance();
      final doc = await FirebaseFirestore.instance
          .collection('AppSettings')
          .doc('terms')
          .get();

      if (!doc.exists) {
        await prefs.remove(keyTerms);
        debugPrint('Terms & Conditions: no document found, cache cleared.');
        return;
      }

      final data = doc.data()!;
      final rawSections = data['sections'] as List<dynamic>? ?? [];
      final payload = {
        'header1':  (data['header1']  ?? '') as String,
        'header2':  (data['header2']  ?? '') as String,
        'sections': rawSections
            .map((e) => {
                  'title':   (e['title']   ?? '') as String,
                  'content': (e['content'] ?? '') as String,
                })
            .toList(),
      };

      await prefs.setString(keyTerms, jsonEncode(payload));
      debugPrint('Terms & Conditions synced successfully.');
    } catch (e) {
      debugPrint('Error syncing Terms & Conditions: $e');
    }
  }

  // ── Voted List (local cache) ──────────────────────────────────────────────────

  /// Appends a single vote entry to the local voted-list cache.
  /// Call this immediately after a successful vote in details.dart.
  /// [entry] should contain: CategoryId, CategoryName, SelectionId,
  /// SelectionName, SelectionCode, SelectionImage, SecretCode, VotedAt (ISO string).
  static Future<void> appendVotedEntry(Map<String, dynamic> entry) async {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(keyVotedList);
      final List<dynamic> list =
          rawJson != null ? jsonDecode(rawJson) as List<dynamic> : [];
      list.add(entry);
      await prefs.setString(keyVotedList, jsonEncode(list));
      debugPrint('VotedList cache: entry appended (total: ${list.length})');
    } catch (e) {
      debugPrint('Error appending voted entry: $e');
    }
  }

  /// Reads all locally cached vote entries for this device.
  static Future<List<Map<String, dynamic>>> getLocalVotedList() async {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(keyVotedList);
      if (rawJson == null) return [];
      return (jsonDecode(rawJson) as List<dynamic>)
          .cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  /// Clears the local voted-list cache (e.g. on logout or fresh sync).
  static Future<void> clearVotedList() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyVotedList);
  }

  // ── Round 2 Voted List (local cache) ─────────────────────────────────────────

  /// Appends a single Round 2 vote entry to the local Round 2 voted-list cache.
  /// Call this immediately after a successful Round 2 vote in details.dart.
  /// [entry] should contain: CategoryId, CategoryName, SelectionId,
  /// SelectionName, SelectionCode, SelectionImage, SecretCode, VotedAt (ISO string).
  static Future<void> appendRound2VotedEntry(Map<String, dynamic> entry) async {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(keyRound2VotedList);
      final List<dynamic> list =
          rawJson != null ? jsonDecode(rawJson) as List<dynamic> : [];
      list.add(entry);
      await prefs.setString(keyRound2VotedList, jsonEncode(list));
      debugPrint('Round2VotedList cache: entry appended (total: ${list.length})');
    } catch (e) {
      debugPrint('Error appending Round 2 voted entry: $e');
    }
  }

  /// Reads all locally cached Round 2 vote entries for this device.
  static Future<List<Map<String, dynamic>>> getLocalRound2VotedList() async {
    try {
      final prefs   = await SharedPreferences.getInstance();
      final rawJson = prefs.getString(keyRound2VotedList);
      if (rawJson == null) return [];
      return (jsonDecode(rawJson) as List<dynamic>)
          .cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  /// Clears the local Round 2 voted-list cache (e.g. on logout or fresh sync).
  static Future<void> clearRound2VotedList() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyRound2VotedList);
  }
}
