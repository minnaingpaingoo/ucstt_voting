import 'dart:convert'; // For jsonDecode
import 'dart:math'; // For Random.secure()
import 'package:crypto/crypto.dart'; // For SHA-1 signing (Cloudinary delete)
import 'package:flutter/foundation.dart'; // For debugPrint
import 'package:http/http.dart' as http; // For http.MultipartRequest and MultipartFile
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ucstt_voting/models/event_config.dart';
import 'package:ucstt_voting/models/voting_models.dart';

/// Typed exception thrown when a secret code fails atomic validation during a vote.
class VoteException implements Exception {
  final String code;
  final String message;

  const VoteException(this.code, this.message);

  @override
  String toString() => message;
}

class DatabaseMethods{

  Future addCategory(String name, String code) async {
    return await FirebaseFirestore.instance.collection('Categories')
      .add({
        'CategoryName': name,
        'CategoryCode': code,
        'Created_At': FieldValue.serverTimestamp(),
      });
  }

  // ── Category duplicate checks ─────────────────────────────────────────────────

  /// Returns true if a Category with [code] already exists (optionally excludes [excludeId]).
  Future<bool> categoryCodeExists(String code, {String excludeId = ''}) async {
    final snap = await FirebaseFirestore.instance
        .collection('Categories')
        .where('CategoryCode', isEqualTo: code.trim())
        .get();
    return snap.docs.any((d) => d.id != excludeId);
  }

  /// Returns true if a Category with [name] already exists (optionally excludes [excludeId]).
  Future<bool> categoryNameExists(String name, {String excludeId = ''}) async {
    final snap = await FirebaseFirestore.instance
        .collection('Categories')
        .where('CategoryName', isEqualTo: name.trim())
        .get();
    return snap.docs.any((d) => d.id != excludeId);
  }

  // ── Selection duplicate check ─────────────────────────────────────────────────

  /// Returns true if a Selection with [code] already exists in [categoryId]
  /// (optionally excludes [excludeId]).
  Future<bool> selectionCodeExists(
      String categoryId, String code, {String excludeId = ''}) async {
    final snap = await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .where('Code', isEqualTo: code.trim())
        .get();
    return snap.docs.any((d) => d.id != excludeId);
  }

  /// Returns true if a Selection with [name] already exists in [categoryId]
  /// (optionally excludes [excludeId]).
  Future<bool> selectionNameExists(
      String categoryId, String name, {String excludeId = ''}) async {
    final snap = await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .where('Name', isEqualTo: name.trim())
        .get();
    return snap.docs.any((d) => d.id != excludeId);
  }

  Future getNumberOfCategory() async{
    return await FirebaseFirestore.instance.collection('Categories').get();
  }

  Future getNumberOfUser() async{
    return await FirebaseFirestore.instance.collection('Users').get();
  }

  Future<int> getNumberOfSecretCode() async {
    final agg = await FirebaseFirestore.instance
        .collection('GenerateCode')
        .count()
        .get();
    return agg.count ?? 0;
  }

  /// Fetches dashboard totals using server-side `.count().get()` aggregations
  /// instead of downloading every user and selection document.
  Future<({int categories, int selections, int users, int votedUsers})>
      getDashboardCounts() async {
    final db = FirebaseFirestore.instance;
    final catSnapFuture = db.collection('Categories').get();
    final usersCountFuture = db.collection('Users').count().get();
    final votedCountFuture =
        db.collection('Users').where('Voted', isEqualTo: 2).count().get();

    final catSnap = await catSnapFuture;
    final selectionCounts = await Future.wait(
      catSnap.docs.map(
        (doc) => doc.reference.collection('Selections').count().get(),
      ),
    );
    final totalSelections = selectionCounts.fold<int>(
      0,
      (total, agg) => total + (agg.count ?? 0),
    );

    final usersAgg = await usersCountFuture;
    final votedAgg = await votedCountFuture;

    return (
      categories: catSnap.docs.length,
      selections: totalSelections,
      users: usersAgg.count ?? 0,
      votedUsers: votedAgg.count ?? 0,
    );
  }

  Future<QuerySnapshot> getNumberOfVotedUser() async {
    return await FirebaseFirestore.instance
        .collection('Users')
        .where('Voted', isEqualTo: 2)
        .get();
  }

  // ── Round 2 ──────────────────────────────────────────────────────────────────

  /// Listens to Round 2 active status from EventConfig.round2Status.
  /// Returns true when the Event Setup "Round 2 Scoring" toggle is ON ('open').
  Stream<bool> getRound2Status() {
    return getEventConfigStream().map((snap) {
      final data = snap.data() as Map<String, dynamic>? ?? {};
      return (data['round2Status'] as String?) == 'open';
    });
  }

  /// Returns the raw round2Status string: 'pending' | 'open' | 'finished'.
  /// Use this when you need to distinguish all three states (e.g. judge dashboard).
  Stream<String> getRound2StatusString() {
    return getEventConfigStream().map((snap) {
      final data = snap.data() as Map<String, dynamic>? ?? {};
      return (data['round2Status'] as String?) ?? 'pending';
    });
  }

  /// Admin: add a new Round 2 candidate.
  Future<DocumentReference> addRound2Candidate(Map<String, dynamic> data) {
    return FirebaseFirestore.instance.collection('Round2Candidates').add({
      ...data,
      'totalPoints': 0,
      'judgeCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Admin: update an existing Round 2 candidate's info (name/code/image).
  Future<void> updateRound2Candidate(
      String candidateId, Map<String, dynamic> data) {
    return FirebaseFirestore.instance
        .collection('Round2Candidates')
        .doc(candidateId)
        .update(data);
  }

  /// Admin: delete a Round 2 candidate.
  Future<void> deleteRound2Candidate(String candidateId) {
    return FirebaseFirestore.instance
        .collection('Round2Candidates')
        .doc(candidateId)
        .delete();
  }

  /// Returns a map of candidateId → points already submitted by [judgeUid]
  /// for the given [categoryId]. Empty map = judge has not submitted yet.
  Future<Map<String, int>> getJudgeScoresForCategory(
      String judgeUid, String categoryId) async {
    final snap = await FirebaseFirestore.instance
        .collection('Round2Votes')
        .doc(judgeUid)
        .collection('Scores')
        .where('categoryId', isEqualTo: categoryId)
        .get();
    return {
      for (final doc in snap.docs)
        doc.id: (doc.data()['points'] as num?)?.toInt() ?? 0,
    };
  }

  /// Judge submits scores for all candidates in a category in one batch.
  /// [scores] = Map<candidateId, points (0-100)>
  /// Each candidate's totalPoints and judgeCount are incremented atomically.
  Future<void> submitRound2CategoryScores({
    required String judgeUid,
    required String categoryId,
    required Map<String, int> scores,
  }) async {
    final db    = FirebaseFirestore.instance;
    final batch = db.batch();

    for (final entry in scores.entries) {
      final candidateId = entry.key;
      final points      = entry.value.clamp(0, 100);

      // Save the judge's individual score (overwrite-safe)
      batch.set(
        db.collection('Round2Votes').doc(judgeUid)
            .collection('Scores').doc(candidateId),
        {
          'judgeUid':    judgeUid,
          'candidateId': candidateId,
          'categoryId':  categoryId,
          'points':      points,
          'submittedAt': FieldValue.serverTimestamp(),
        },
      );

      // Aggregate: create-or-merge so the doc doesn't need to pre-exist.
      // batch.update() throws NOT_FOUND if the document is missing;
      // batch.set(..., merge: true) creates it on first submission.
      batch.set(
        db.collection('Round2Candidates').doc(candidateId),
        {
          'candidateId': candidateId,
          'categoryId':  categoryId,
          'totalPoints': FieldValue.increment(points),
          'judgeCount':  FieldValue.increment(1),
        },
        SetOptions(merge: true),
      );
    }

    await batch.commit();
  }

  Stream<List<Map<String, dynamic>>> getCategoriesStream() {
    return FirebaseFirestore.instance.collection('Categories').orderBy('CategoryName').snapshots().map(
      (snapshot) {
        return snapshot.docs.map((doc) {
          return {
            'Id': doc.id,
            'Name': doc['CategoryName'],
          };
        }).toList();
      },
    );
  }

  /// Same as [getCategoriesStream] but ordered by CategoryCode ascending.
  /// Also includes the 'Code' field for display/sort purposes.
  Stream<List<Map<String, dynamic>>> getCategoriesByCodeStream() {
    return FirebaseFirestore.instance
        .collection('Categories')
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => CategoryModel.fromMap(doc.id, doc.data()).toMap())
              .toList();
          list.sort((a, b) => naturalCodeSortKey(a['Code'] as String)
              .compareTo(naturalCodeSortKey(b['Code'] as String)));
          return list;
        });
  }

  Stream<List<Map<String, dynamic>>> getSelectionByCategory(String categoryId) {
    return FirebaseFirestore.instance
      .collection('Categories')
      .doc(categoryId)
      .collection('Selections')
      .orderBy('Code')
      .snapshots()
      .map((snapshot){
        return snapshot.docs.map((doc) {
          return {
            'Id': doc.id,
            'Name': doc['Name'],
            'Code': doc['Code'],
            'Image': doc['Image'],
            'Details': doc['Details'],
            'isVisible': doc['isVisible']
          };
        }).toList();
      });
  }

  // Local data methods for voters
  Future<List<Map<String, dynamic>>> getLocalCategories() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? categoriesJson = prefs.getString('local_categories_data');
      if (categoriesJson != null) {
        final List<dynamic> decoded = jsonDecode(categoriesJson);
        final cats = decoded.cast<Map<String, dynamic>>();
        // Always sort by CategoryCode (falls back to Name if Code not yet synced)
        cats.sort((a, b) {
          final codeA = (a['Code'] as String? ?? a['Name'] as String? ?? '').toLowerCase();
          final codeB = (b['Code'] as String? ?? b['Name'] as String? ?? '').toLowerCase();
          return codeA.compareTo(codeB);
        });
        return cats;
      }
    } catch (e) {
      debugPrint("Error reading local categories: $e");
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getLocalSelectionsByCategory(String categoryId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? selectionsJson = prefs.getString('local_selections_data_$categoryId');
      if (selectionsJson != null) {
        final List<dynamic> decoded = jsonDecode(selectionsJson);
        return decoded.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint("Error reading local selections: $e");
    }
    return [];
  }


  /// Reads the locally cached previous-year winners list.
  /// Returns an empty list if no data has been synced yet.
  Future<List<Map<String, dynamic>>> getLocalPreviousWinners() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? json = prefs.getString('local_previous_winners_data');
      if (json != null) {
        final List<dynamic> decoded = jsonDecode(json);
        return decoded.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('Error reading local previous winners: $e');
    }
    return [];
  }


  /// Reads the locally cached current-year winners list.
  /// Each entry has: { 'title': String, 'name': String, 'image': String }
  /// Returns an empty list if no sync has been done yet.
  Future<List<Map<String, dynamic>>> getLocalCurrentWinners() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? json = prefs.getString('local_current_winners_data');
      if (json != null) {
        final List<dynamic> decoded = jsonDecode(json);
        return decoded.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('Error reading local current winners: $e');
    }
    return [];
  }

  /// Reads the locally cached classes list.
  /// Each entry: { 'Id': String, 'Code': String, 'Name': String,
  ///               'AcademicYear': String, 'MajorName': String }
  Future<List<Map<String, dynamic>>> getLocalClasses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? json = prefs.getString('local_classes_data');
      if (json != null) {
        final List<dynamic> decoded = jsonDecode(json);
        return decoded.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('Error reading local classes: $e');
    }
    return [];
  }

  Future updateCategory(String categoryId, String categoryName, String categoryCode) async {
    return await FirebaseFirestore.instance
      .collection('Categories')
      .doc(categoryId)
      .update({
        'CategoryName': categoryName,
        'CategoryCode': categoryCode,
    });
  }

  Future deleteCategory(String categoryId) async {
    return await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .delete();
  }

  Future<String?> getCategoryIdByName(String categoryName) async {
    final querySnapshot = await FirebaseFirestore.instance
        .collection('Categories')
        .where('CategoryName', isEqualTo: categoryName)
        .limit(1)
        .get();

    if (querySnapshot.docs.isNotEmpty) {
      return querySnapshot.docs.first.id; // categoryId
    }
    return null; // If no category found
  }

  Future addSelection(Map<String, dynamic> userInfoMap, String categoryId) async{
    return await FirebaseFirestore.instance
      .collection('Categories')
      .doc(categoryId)
      .collection('Selections')
      .add(userInfoMap);
  }

  Future<List<Map<String, dynamic>>> getAllSelections() async {
    List<Map<String, dynamic>> allSelections = [];

    try {
      // Reference to the 'Categories' collection
      CollectionReference categoriesRef = FirebaseFirestore.instance.collection('Categories');

      // Fetch all 'CategoryId' documents
      QuerySnapshot categoriesSnapshot = await categoriesRef.get();

      for (QueryDocumentSnapshot categoryDoc in categoriesSnapshot.docs) {
        String categoryId = categoryDoc.id;

        // Reference to the 'Selections' collection under this 'CategoryId'
        CollectionReference selectionsRef = categoriesRef.doc(categoryId).collection('Selections');

        // Fetch all 'SelectionId' documents in the 'Selections' collection
        QuerySnapshot selectionsSnapshot = await selectionsRef.get();

        for (QueryDocumentSnapshot selectionDoc in selectionsSnapshot.docs) {
          // Add each selection with its category ID for context
          allSelections.add({
            'categoryId': categoryId,
            'selectionId': selectionDoc.id,
            'selectionData': selectionDoc.data(),
          });
        }
      }

      return allSelections;
    } catch (e) {
      debugPrint('Error fetching selections: $e');
      return [];
    }
  }

  Future getCategorySnapshot()async{
    return await FirebaseFirestore.instance
      .collection('Categories')
      .orderBy('CategoryName')
      .get();
  }

  Future getSelectionSnapshot(String categoryId) async{
    return await FirebaseFirestore.instance
      .collection('Categories')
      .doc(categoryId)
      .collection('Selections')
      .orderBy('Code')
      .get();
  }

  Future<void> updateSelectionVisibility(String categoryId, String selectionId, bool isVisible) async {
    await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId)
        .update({'isVisible': isVisible});
  }

  /// Returns true if [selectionId] has received at least one vote.
  /// Reads the Selection's own `Votes` counter — no VoteList access needed.
  Future<bool> selectionHasVotes(String categoryId, String selectionId) async {
    final doc = await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId)
        .get();
    final votes = (doc.data()?['Votes'] ?? 0) as int;
    debugPrint('[selectionHasVotes] selectionId=$selectionId Votes=$votes');
    return votes > 0;
  }

  Future<void> deleteSelection(String categoryId, String selectionId) async {
    // Fetch existing image URL before deleting the document
    final doc = await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId)
        .get();
    final imageUrl = doc.data()?['Image'] as String? ?? '';

    // Delete Firestore document first
    await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId)
        .delete();

    // Then permanently delete from Cloudinary
    if (imageUrl.isNotEmpty) {
      await _deleteCloudinaryByUrl(imageUrl);
    }
  }

  // ── Cloudinary configuration ─────────────────────────────────────────────────
  // Pass secrets at build time via --dart-define (or move deletes to a Cloud Function):
  //   flutter build web --dart-define=CLOUDINARY_API_KEY=... --dart-define=CLOUDINARY_API_SECRET=...
  static const String _cloudName = String.fromEnvironment(
    'CLOUDINARY_CLOUD_NAME',
    defaultValue: 'dq4rwikpu',
  );
  static const String _uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
    defaultValue: 'profile',
  );
  static const String _apiKey = String.fromEnvironment('CLOUDINARY_API_KEY');
  static const String _apiSecret = String.fromEnvironment('CLOUDINARY_API_SECRET');
  static const String _cloudinaryDeleteFnUrl = String.fromEnvironment(
    'CLOUDINARY_DELETE_FUNCTION_URL',
    defaultValue:
        'https://ucsttvoting.netlify.app/.netlify/functions/delete-cloudinary',
  );

  /// Permanently deletes a Cloudinary image by URL.
  /// Preferred: calls the Admin-authenticated `deleteCloudinaryImage` Cloud
  /// Function when `CLOUDINARY_DELETE_FUNCTION_URL` is provided via --dart-define.
  /// Fallback: uses build-time `--dart-define` Cloudinary credentials if set.
  Future<void> _deleteCloudinaryByUrl(String secureUrl) async {
    if (_cloudinaryDeleteFnUrl.isNotEmpty) {
      try {
        final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
        if (idToken == null) {
          debugPrint('[Cloudinary] Skipping delete: no signed-in admin token.');
          return;
        }
        final response = await http.post(
          Uri.parse(_cloudinaryDeleteFnUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode({'secureUrl': secureUrl}),
        );
        debugPrint(
          '[Cloudinary] Cloud Function delete (${response.statusCode}): ${response.body}',
        );
      } catch (e) {
        debugPrint('[Cloudinary] Cloud Function delete error: $e');
      }
      return;
    }

    if (_apiKey.isEmpty || _apiSecret.isEmpty) {
      debugPrint(
        '[Cloudinary] Skipping remote delete: set CLOUDINARY_DELETE_FUNCTION_URL '
        '(recommended) via --dart-define.',
      );
      return;
    }
    try {
      // URL pattern: .../image/upload/v{ver}/{public_id}.{ext}
      // or with folder: .../image/upload/v{ver}/folder/file.ext
      const uploadMarker = '/image/upload/';
      final idx = secureUrl.indexOf(uploadMarker);
      if (idx == -1) return; // not a Cloudinary URL

      // Everything after '/image/upload/' (strip leading version segment v12345/)
      var afterUpload = secureUrl.substring(idx + uploadMarker.length);

      // Strip version prefix if present: "v1234567890/"
      final versionRegex = RegExp(r'^v\d+/');
      afterUpload = afterUpload.replaceFirst(versionRegex, '');

      // Strip file extension
      final dotIdx = afterUpload.lastIndexOf('.');
      final publicId = dotIdx != -1 ? afterUpload.substring(0, dotIdx) : afterUpload;

      if (publicId.isEmpty) return;

      final timestamp = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
      final toSign = 'public_id=$publicId&timestamp=$timestamp$_apiSecret';
      final signature = sha1.convert(utf8.encode(toSign)).toString();

      final response = await http.post(
        Uri.parse('https://api.cloudinary.com/v1_1/$_cloudName/image/destroy'),
        body: {
          'public_id': publicId,
          'api_key':   _apiKey,
          'timestamp': timestamp,
          'signature': signature,
        },
      );

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        debugPrint('[Cloudinary] delete result for $publicId: ${json['result']}');
      } else {
        debugPrint('[Cloudinary] delete failed (${response.statusCode}): ${response.body}');
      }
    } catch (e) {
      debugPrint('[Cloudinary] _deleteCloudinaryByUrl error: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getCategories() async {
    final snapshot = await FirebaseFirestore.instance.collection('Categories').get();
    return snapshot.docs.map((doc) => {'CategoryId': doc.id, 'Name': doc['CategoryName']}).toList();
  }

  Future<String?> uploadImageToCloudinary(Uint8List imageBytes, String fileName) async {
    final Uri url = Uri.parse('https://api.cloudinary.com/v1_1/$_cloudName/image/upload');

    try {
      var request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = _uploadPreset
        ..files.add(http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: fileName,
        ));

      var response = await request.send();

      if (response.statusCode == 200) {
        var responseData = jsonDecode(await response.stream.bytesToString());
        return responseData['secure_url']; // Image URL
      } else {
        var errorResponse = await response.stream.bytesToString();
        debugPrint('Error response: $errorResponse');
        return null;
      }
    } catch (e) {
      debugPrint('Error uploading image: $e');
      return null;
    }
  }

  Future<void> updateSelection(
    String categoryId,
    String selectionId,
    String name,
    String code,
    String details,
    String newImageUrl, {
    String oldImageUrl = '',
  }) async {
    await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId)
        .update({
      'Name': name,
      'Code': code,
      'Details': details,
      'Image': newImageUrl,
    });

    // Permanently delete the old image from Cloudinary if it changed
    if (oldImageUrl.isNotEmpty && oldImageUrl != newImageUrl) {
      await _deleteCloudinaryByUrl(oldImageUrl);
    }
  }

  Stream<QuerySnapshot<Object?>> getTopFiveSelection(String categoryId){
    return FirebaseFirestore.instance
      .collection('Categories')
      .doc(categoryId)
      .collection('Selections')
      .orderBy('Votes', descending: true)
      .limit(5)
      .snapshots();
  }

  Stream<QuerySnapshot<Object?>> getAllSelectionList(String categoryId){
    return FirebaseFirestore.instance
      .collection('Categories')
      .doc(categoryId)
      .collection('Selections')
      .orderBy('Code')
      .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> fetchUsers() {
    return FirebaseFirestore.instance
      .collection('Users')
      .snapshots();
  }

  Future<({int totalUsers, int votedUsers})> getUserParticipationCounts() async {
    final usersCol = FirebaseFirestore.instance.collection('Users');
    final results = await Future.wait([
      usersCol.count().get(),
      usersCol.where('Voted', isGreaterThanOrEqualTo: 1).count().get(),
    ]);
    return (
      totalUsers: results[0].count ?? 0,
      votedUsers: results[1].count ?? 0,
    );
  }

  Future<QuerySnapshot<Map<String, dynamic>>> getAllUsers() {
    return FirebaseFirestore.instance
      .collection('Users')
      .get();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> fetchVotedList(String userId) {
    return FirebaseFirestore.instance
      .collection('VoteList')
      .doc(userId)
      .collection('Vote')
      .snapshots();
  }

  /// Fetches Round 2 voter votes from Firestore as a one-time read.
  /// Used as fallback in voted_list.dart when local Round 2 cache is empty.
  Future<QuerySnapshot<Map<String, dynamic>>> fetchRound2VotedListOnce(
      String userId) {
    return FirebaseFirestore.instance
        .collection('Round2VoteList')
        .doc(userId)
        .collection('Vote')
        .get();
  }

  Future addUserDetail(Map<String, dynamic> userInfoMap, String userId) async{
    return await FirebaseFirestore.instance
      .collection('Users')
      .doc(userId)
      .set(userInfoMap);
  }

  Future updateUserName(String userId, String name) async{
    return await FirebaseFirestore.instance
      .collection('Users')
      .doc(userId)
      .update({"Name": name});
  }

  Future updateUserClassName(String userId, String className) async{
    return await FirebaseFirestore.instance
      .collection('Users')
      .doc(userId)
      .update({"Class": className});
  }

  Future updateVoteCount(String categoryId, String selectionId) async{
    return await FirebaseFirestore.instance
      .collection('Categories')
      .doc(categoryId)
      .collection('Selections')
      .doc(selectionId)
      .update({
        'Votes': FieldValue.increment(1),
      });
  }

  Future<Map<String, dynamic>> getSelectionDetail(String categoryId, String selectionId) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId)
        .get();

    if (snapshot.exists) {
      return snapshot.data()!;
    } else {
      throw Exception("Selection not found");
    }
  }


  Future<QuerySnapshot> getSecretCode(String secretCode) async{
    return await FirebaseFirestore.instance
      .collection('GenerateCode')
      .where(FieldPath.documentId, isEqualTo: secretCode) // Match document ID
      .get();
  }

  Future deleteSecretCode(String secretCode) async{
    return await FirebaseFirestore.instance
      .collection("GenerateCode")
      .doc(secretCode)
      .delete();
  }

  Stream<QuerySnapshot> getSecretCodeSnapshot(){
    return FirebaseFirestore.instance
      .collection('GenerateCode')
      .orderBy('Code')
      .snapshots();
  }

  Future updateSecretCodeStatus(String secretCode, String status) async{
    return await FirebaseFirestore.instance
      .collection('GenerateCode')
      .doc(secretCode)
      .update({
        'Status': status,
      });
  }

   Future updateUserVoteCount(String userId) async{
    return await FirebaseFirestore.instance
      .collection('Users')
      .doc(userId)
      .update({
        'Voted': FieldValue.increment(1),
      });
  }

  /// Saves vote data with denormalized name fields so analytics never needs
  /// extra Firestore reads per vote record.
  Future saveVoteData(String userId, Map<String, dynamic> voteData) async {
    return await FirebaseFirestore.instance
        .collection('VoteList')
        .doc(userId)
        .collection('Vote')
        .add(voteData);
  }

  /// Validates the secret code document inside a Firestore transaction and throws
  /// [VoteException] if it cannot be redeemed.
  void _assertSecretCodeRedeemable(DocumentSnapshot<Map<String, dynamic>> snap) {
    if (!snap.exists) {
      throw const VoteException('code-not-found', 'Invalid Secret Code');
    }
    final status = snap.data()?['Status'] as String?;
    if (status == 'Voted') {
      throw const VoteException(
        'code-already-voted',
        'Your Secret Code is already Voted.',
      );
    }
    if (status == 'Pending') {
      throw const VoteException(
        'code-pending',
        'Your Secret Code is not confirmed. Contact to the admin',
      );
    }
    if (status != 'Done') {
      throw const VoteException(
        'code-invalid-status',
        'Invalid status for Secret Code.',
      );
    }
  }

  /// Commits a Round 1 vote in a single atomic Firestore transaction so the
  /// same secret code cannot be double-spent by concurrent requests.
  Future<void> commitVote({
    required String userId,
    required String secretCode,
    required String categoryId,
    required String selectionId,
    required Map<String, dynamic> voteData,
  }) async {
    final db = FirebaseFirestore.instance;
    final codeRef = db.collection('GenerateCode').doc(secretCode);
    final userRef = db.collection('Users').doc(userId);
    final voteRef = db.collection('VoteList').doc(userId).collection('Vote').doc();
    final selRef = db
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId);

    await db.runTransaction((tx) async {
      // 1. Atomically verify the secret code is still redeemable ('Done')
      final codeSnap = await tx.get(codeRef);
      _assertSecretCodeRedeemable(codeSnap);

      // 2. Mark secret code as Voted
      tx.update(codeRef, {'Status': 'Voted'});

      // 3. Increment user's vote counter
      tx.update(userRef, {'Voted': FieldValue.increment(1)});

      // 4. Save the vote record
      tx.set(voteRef, voteData);

      // 5. Increment selection's vote counter
      tx.update(selRef, {'Votes': FieldValue.increment(1)});
    });
  }

  /// Generates [count] unique cryptographically secure secret codes.
  static List<String> generateUniqueCodes(
    int count, {
    int length = 8,
    Random? random,
  }) {
    if (count <= 0) return const [];
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rng = random ?? Random.secure();
    final unique = <String>{};
    while (unique.length < count) {
      final code = String.fromCharCodes(
        List.generate(length, (_) => chars.codeUnitAt(rng.nextInt(chars.length))),
      );
      unique.add(code);
    }
    return unique.toList(growable: false);
  }

  /// Bulk-generates [count] secret codes using as many 500-op batches as needed.
  /// Removes the old 100-code cap.
  Future<void> generateSecretCodes(int count) async {
    final List<String> codes = generateUniqueCodes(count);

    // Firestore batch max = 500 ops — split accordingly
    const batchSize = 499;
    for (int offset = 0; offset < codes.length; offset += batchSize) {
      final batch = FirebaseFirestore.instance.batch();
      final slice = codes.sublist(offset, (offset + batchSize).clamp(0, codes.length));
      for (final code in slice) {
        final ref = FirebaseFirestore.instance.collection('GenerateCode').doc(code);
        batch.set(ref, {
          'Code': code,
          'Status': 'Pending',
          'CreatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
  }

  Future getVotingList(String userId) async{
    return FirebaseFirestore.instance
      .collection('VoteList')
      .doc(userId)
      .collection('Vote')
      .get();
  }

  Future<bool> hasAlreadyVoted(String userId, String categoryId) async {
    final querySnapshot = await FirebaseFirestore.instance
        .collection('VoteList')
        .doc(userId)
        .collection('Vote')
        .where('CategoryId', isEqualTo: categoryId)
        .get();

    return querySnapshot.docs.isNotEmpty; // Returns true if the category exists
  }

  /// Returns the number of votes [userId] has cast in [categoryId].
  /// Used by the two_round flow where up to 2 votes per category are allowed.
  Future<int> getVoteCountForCategory(String userId, String categoryId) async {
    final snap = await FirebaseFirestore.instance
        .collection('VoteList')
        .doc(userId)
        .collection('Vote')
        .where('CategoryId', isEqualTo: categoryId)
        .get();
    return snap.docs.length;
  }

  /// Returns all SelectionIds the user has already voted for in [categoryId].
  /// Prevents voting for the same selection more than once per category.
  Future<List<String>> getVotedSelectionIds(
      String userId, String categoryId) async {
    final snap = await FirebaseFirestore.instance
        .collection('VoteList')
        .doc(userId)
        .collection('Vote')
        .where('CategoryId', isEqualTo: categoryId)
        .get();
    return snap.docs
        .map((d) => (d.data()['SelectionId'] as String?) ?? '')
        .toList();
  }
  Future closeVote(bool status) async{
    return await FirebaseFirestore.instance
      .collection('CloseVote')
      .doc('close')
      .set({"Status": status});
  }

  /// Returns true when Round 1 voting is CLOSED.
  /// Reads EventConfig.round1Status — the same field the Event Setup toggle writes.
  Future<bool> getCloseVoteStatus() async {
    final cfg = await getEventConfig();
    return (cfg['round1Status'] as String?) == 'closed';
  }

  /// Live stream — emits true (closed) when voters can NOT vote.
  /// Voting is OPEN when:
  ///   • round1Status == 'open'  (Round 1 is live)
  ///   • round2Status == 'open' AND round2ScoringMode == 'both' (public Round 2 vote)
  /// Voting is CLOSED in all other cases (closed, finished, event over).
  Stream<bool> getCloseVoteStatusStream() {
    return getEventConfigStream().map((snap) {
      final data = snap.data() as Map<String, dynamic>?;
      return EventConfig.fromMap(data).isVotingClosed;
    });
  }

  Future<String?> getCategoryNameById(String categoryId) async {
    try {
      final docSnapshot = await FirebaseFirestore.instance
          .collection('Categories')
          .doc(categoryId)
          .get();

      if (docSnapshot.exists) {
        return docSnapshot.data()?['CategoryName'];
      } else {
        return null;
      }
    } catch (e) {
      debugPrint('Error fetching category name: $e');
      return null;
    }
  }

  Future<String?> getUserNameById(String userId) async {
    try {
      final docSnapshot = await FirebaseFirestore.instance
          .collection('Users')
          .doc(userId)
          .get();

      if (docSnapshot.exists) {
        return docSnapshot.data()?['Name'];
      } else {
        return null;
      }
    } catch (e) {
      debugPrint('Error fetching user name: $e');
      return null;
    }
  }

  Future deleteUser(String userId) async {
    return await FirebaseFirestore.instance
        .collection('Users')
        .doc(userId)
        .delete();
  }

  // ── Previous Winners (last-year results shown on Home) ─────────────────────

  /// Fetches a single previous-year winner document (role = 'King'|'Queen'|'Prince'|'Princess').
  Future<Map<String, dynamic>?> getPreviousWinner(String role) async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('PreviousWinners')
          .doc(role)
          .get();
      return snapshot.exists ? snapshot.data() : null;
    } catch (e) {
      debugPrint('Error fetching previous winner ($role): $e');
      return null;
    }
  }

  /// Creates or updates a previous-year winner document.
  Future<void> setPreviousWinner(
      String role, String name, String imageUrl) async {
    await FirebaseFirestore.instance
        .collection('PreviousWinners')
        .doc(role)
        .set({'Name': name, 'Image': imageUrl});
  }

  /// Deletes a previous-year winner document.
  Future<void> deletePreviousWinner(String role) async {
    await FirebaseFirestore.instance
        .collection('PreviousWinners')
        .doc(role)
        .delete();
  }

  // -- Category-based Previous Winners ------------------------------------

  Future<Map<String, dynamic>?> getCategoryPreviousWinner(String categoryId) async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('PreviousWinners')
          .doc(categoryId)
          .get();
      return snap.exists ? snap.data() : null;
    } catch (e) {
      debugPrint('Error: $e');
      return null;
    }
  }

  Future<void> setCategoryPreviousWinner(
    String categoryId, String categoryName, String winnerName, String imageUrl,
    {String prizeName = ''}) async {
    await FirebaseFirestore.instance
        .collection('PreviousWinners')
        .doc(categoryId)
        .set({
      'CategoryId':   categoryId,
      'CategoryName': categoryName,
      'Name':         winnerName,
      'Image':        imageUrl,
      'PrizeName':    prizeName,
    });
  }

  Future<void> deleteCategoryPreviousWinner(String categoryId) async {
    await FirebaseFirestore.instance
        .collection('PreviousWinners')
        .doc(categoryId)
        .delete();
  }

  // ── Class duplicate checks ───────────────────────────────────────────────────

  /// Returns true if a class with [code] already exists (excluding [excludeId]).
  Future<bool> classCodeExists(String code, {String excludeId = ''}) async {
    final snap = await FirebaseFirestore.instance
        .collection('Classes')
        .where('ClassCode', isEqualTo: code.trim())
        .get();
    return snap.docs.any((d) => d.id != excludeId);
  }

  /// Returns true if a class with [name] already exists (excluding [excludeId]).
  Future<bool> classNameExists(String name, {String excludeId = ''}) async {
    final snap = await FirebaseFirestore.instance
        .collection('Classes')
        .where('ClassName', isEqualTo: name.trim())
        .get();
    return snap.docs.any((d) => d.id != excludeId);
  }

  Future<void> addClass(String code, String name, String academicYear, String majorName) async {
    await FirebaseFirestore.instance.collection('Classes').add({
      'ClassCode':    code,
      'ClassName':    name,
      'AcademicYear': academicYear,
      'MajorName':    majorName,
      'Created_At':   FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot> getClassesStream() {
    return FirebaseFirestore.instance
        .collection('Classes')
        .orderBy('ClassCode')
        .snapshots();
  }

  Future<void> updateClass(
      String classId, String code, String name, String academicYear, String majorName) async {
    await FirebaseFirestore.instance
        .collection('Classes')
        .doc(classId)
        .update({
      'ClassCode':    code,
      'ClassName':    name,
      'AcademicYear': academicYear,
      'MajorName':    majorName,
    });
  }

  Future<void> deleteClass(String classId) async {
    await FirebaseFirestore.instance
        .collection('Classes')
        .doc(classId)
        .delete();
  }



  // ══════════════════════════════════════════════════════════════════════════
  // ── ROUND 2 — Event Config ────────────────────────────────────────────────
  // ══════════════════════════════════════════════════════════════════════════

  static const _kEventCfgDoc = 'current';

  Future<Map<String, dynamic>> getEventConfig() async {
    final snap = await FirebaseFirestore.instance
        .collection('EventConfig')
        .doc(_kEventCfgDoc)
        .get();
    if (snap.exists) return snap.data()!;
    return {
      'eventType':             'one_round',
      'round1TopN':            5,
      'round1Status':          'open',
      'round2Status':          'pending',
      'round2ScoringMode':     'judges_only',
      'round2JudgeCount':      3,
      'round2FinalistsLocked': false,
      'eventStatus':           'active',   // active | finished
    };
  }

  Stream<DocumentSnapshot> getEventConfigStream() {
    return FirebaseFirestore.instance
        .collection('EventConfig')
        .doc(_kEventCfgDoc)
        .snapshots();
  }

  Future<void> updateEventConfig(Map<String, dynamic> data) async {
    await FirebaseFirestore.instance
        .collection('EventConfig')
        .doc(_kEventCfgDoc)
        .set(data, SetOptions(merge: true));
  }

  /// Resets all event lifecycle fields back to their starting state.
  ///
  /// Preserved (not touched): eventType, round1TopN, round2ScoringMode,
  ///   round2JudgeCount — so the admin doesn't have to reconfigure everything.
  ///
  /// Reset fields:
  ///   round1Status          → 'open'
  ///   round2Status          → 'pending'
  ///   eventStatus           → 'active'
  ///   round2FinalistsLocked → false  (re-enables EventType chips)
  ///
  /// Also unlocks every Round2Finalists document (isLocked = false) so
  /// the EventType selection becomes editable again.
  Future<void> resetEventConfig() async {
    final db = FirebaseFirestore.instance;

    // 1. Reset lifecycle fields in EventConfig
    await db.collection('EventConfig').doc(_kEventCfgDoc).set({
      'round1Status':          'closed',
      'round2Status':          'pending',
      'eventStatus':           'active',
      'round2FinalistsLocked': false,
    }, SetOptions(merge: true));

    // 2. Unlock all Round2Finalists docs so EventType chips become editable
    final finalistsSnap = await db.collection('Round2Finalists').get();
    if (finalistsSnap.docs.isNotEmpty) {
      final batch = db.batch();
      for (final doc in finalistsSnap.docs) {
        batch.update(doc.reference, {'isLocked': false});
      }
      await batch.commit();
    }
  }

  // ── DEV PANEL — Result Reset helpers ─────────────────────────────────────

  /// Deletes all docs in a named [collectionGroup] whose Firestore path
  /// starts with [pathPrefix].  Works even when the parent document was never
  /// explicitly created (e.g. VoteList/{uid} never set, only its Vote sub-col).
  /// Batches in chunks of 450 to stay under the 500-op Firestore limit.
  Future<void> _deleteCollectionGroupByPrefix(
      String collectionName, String pathPrefix) async {
    final db   = FirebaseFirestore.instance;
    final snap = await db.collectionGroup(collectionName).get();
    final matching = snap.docs
        .where((d) => d.reference.path.startsWith(pathPrefix))
        .toList();
    if (matching.isEmpty) return;
    const kMax = 450;
    for (int i = 0; i < matching.length; i += kMax) {
      final slice = matching.skip(i).take(kMax).toList();
      final batch = db.batch();
      for (final doc in slice) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  /// Deletes all top-level documents directly in [collectionPath].
  /// Used to clean up parent docs (if they exist) after subcollection wipe.
  Future<void> _deleteTopLevelDocs(String collectionPath) async {
    final db   = FirebaseFirestore.instance;
    final snap = await db.collection(collectionPath).get();
    if (snap.docs.isEmpty) return;
    const kMax = 450;
    for (int i = 0; i < snap.docs.length; i += kMax) {
      final slice = snap.docs.skip(i).take(kMax).toList();
      final batch = db.batch();
      for (final doc in slice) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  /// Clears all Round 1 vote data:
  ///   • Deletes every VoteList/{userId}/Vote document (via collectionGroup)
  ///   • Deletes parent VoteList/{userId} docs (if they exist)
  ///   • Resets Votes = 0 on every Categories/*/Selections/* document
  ///   • Resets Voted = 0 on Users who have Voted > 0
  Future<void> resetRound1Results() async {
    final db = FirebaseFirestore.instance;

    // 1. Wipe all Round-1 vote documents (subcollections + parent docs)
    await _deleteCollectionGroupByPrefix('Vote', 'VoteList/');
    await _deleteTopLevelDocs('VoteList');

    // 2. Reset Votes = 0 on every selection
    final catSnap = await db.collection('Categories').get();
    for (final catDoc in catSnap.docs) {
      final selSnap = await catDoc.reference.collection('Selections').get();
      if (selSnap.docs.isNotEmpty) {
        const kMax = 450;
        for (int i = 0; i < selSnap.docs.length; i += kMax) {
          final slice = selSnap.docs.skip(i).take(kMax).toList();
          final batch = db.batch();
          for (final doc in slice) {
            batch.update(doc.reference, {'Votes': 0});
          }
          await batch.commit();
        }
      }
    }

    // 3. Reset Voted = 0 on users who had voted
    final votedUsersSnap =
        await db.collection('Users').where('Voted', isGreaterThan: 0).get();
    if (votedUsersSnap.docs.isNotEmpty) {
      const kMax = 450;
      for (int i = 0; i < votedUsersSnap.docs.length; i += kMax) {
        final slice = votedUsersSnap.docs.skip(i).take(kMax).toList();
        final batch = db.batch();
        for (final doc in slice) {
          batch.update(doc.reference, {'Voted': 0});
        }
        await batch.commit();
      }
    }
  }

  /// Clears all Round 2 data:
  ///   • Round2VoteList/{userId}/Vote  (via collectionGroup)
  ///   • Round2JudgeScores/{catId}/Judges  (via collectionGroup)
  ///   • Round2Results/{catId}/Selections  (via collectionGroup + path filter)
  ///   • Round2Votes/{judgeUid}/Scores  (judge score subcollection)
  ///   • Round2Candidates  (flat top-level docs)
  ///   • Round2Finalists   (flat top-level docs)
  ///   • Re-activates all category selections (isActive = true)
  ///   • Resets round2FinalistsLocked = false in EventConfig
  Future<void> resetRound2Results() async {
    final db = FirebaseFirestore.instance;

    // ── Voter votes ──────────────────────────────────────────────────────────
    await _deleteCollectionGroupByPrefix('Vote', 'Round2VoteList/');
    await _deleteTopLevelDocs('Round2VoteList');

    // ── Judge score docs (legacy) ────────────────────────────────────────────
    await _deleteCollectionGroupByPrefix('Judges',     'Round2JudgeScores/');
    await _deleteTopLevelDocs('Round2JudgeScores');

    // ── Round2Results ────────────────────────────────────────────────────────
    await _deleteCollectionGroupByPrefix('Selections', 'Round2Results/');
    await _deleteTopLevelDocs('Round2Results');

    // ── Round2Votes (judge scoring system) ───────────────────────────────────
    await _deleteCollectionGroupByPrefix('Scores', 'Round2Votes/');
    await _deleteTopLevelDocs('Round2Votes');

    // ── Round2Candidates ─────────────────────────────────────────────────────
    await _deleteTopLevelDocs('Round2Candidates');

    // ── Round2Finalists ──────────────────────────────────────────────────────
    await _deleteTopLevelDocs('Round2Finalists');

    // ── Re-activate all selections (undo closeNonFinalistSelections) ─────────
    final catSnap = await db.collection('Categories').get();
    for (final catDoc in catSnap.docs) {
      final selSnap = await catDoc.reference.collection('Selections').get();
      if (selSnap.docs.isNotEmpty) {
        const kMax = 450;
        for (int i = 0; i < selSnap.docs.length; i += kMax) {
          final slice = selSnap.docs.skip(i).take(kMax).toList();
          final batch = db.batch();
          for (final doc in slice) {
            batch.update(doc.reference, {'isActive': true});
          }
          await batch.commit();
        }
      }
    }

    // ── Reset finalists-locked flag in EventConfig ────────────────────────────
    await db.collection('EventConfig').doc(_kEventCfgDoc).update({
      'round2FinalistsLocked': false,
    });
  }

  /// Resets ALL results (Round 1 + Round 2).
  Future<void> resetAllResults() async {
    await resetRound1Results();
    await resetRound2Results();
  }



  Future<void> createJudge(String uid, String name, String email,
      {List<String> assignedCategories = const []}) async {
    await FirebaseFirestore.instance.collection('Judges').doc(uid).set({
      'name':               name,
      'email':              email,
      'role':               'judge',
      'assignedCategories': assignedCategories,
      'createdAt':          FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateJudge(String uid,
      {String? name, List<String>? assignedCategories}) async {
    final data = <String, dynamic>{};
    if (name != null)               data['name']               = name;
    if (assignedCategories != null) data['assignedCategories'] = assignedCategories;
    await FirebaseFirestore.instance.collection('Judges').doc(uid).update(data);
  }

  Future<void> deleteJudge(String uid) async {
    await FirebaseFirestore.instance.collection('Judges').doc(uid).delete();
  }

  Future<Map<String, dynamic>?> getJudgeById(String uid) async {
    final snap = await FirebaseFirestore.instance
        .collection('Judges').doc(uid).get();
    return snap.exists ? {'id': snap.id, ...snap.data()!} : null;
  }

  Stream<QuerySnapshot> getJudgesStream() {
    return FirebaseFirestore.instance
        .collection('Judges')
        .orderBy('name')
        .snapshots();
  }

  // ── ROUND 2 — Finalists ───────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> computeTopNFinalists(
      String categoryId, int topN) async {
    // Fetch all selections without orderBy (avoids needing a Firestore index)
    // then sort by Votes descending client-side and take the top N.
    final snap = await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .get();

    final all = snap.docs.map((d) => {
      'id':            d.id,
      'name':          d.data()['Name']  ?? '',
      'selectionCode': d.data()['Code']  ?? '',
      'r1VoteCount':   (d.data()['Votes'] as num?)?.toInt() ?? 0,
    }).toList();

    // Sort by vote count descending
    all.sort((a, b) =>
        (b['r1VoteCount'] as int).compareTo(a['r1VoteCount'] as int));

    // Return only the top N
    return all.length > topN ? all.sublist(0, topN) : all;
  }

  Future<void> saveFinalists(
      String categoryId, List<Map<String, dynamic>> selections) async {
    await FirebaseFirestore.instance
        .collection('Round2Finalists')
        .doc(categoryId)
        .set({'selections': selections, 'isLocked': false, 'lockedAt': null});
  }

  Future<void> lockFinalists(String categoryId) async {
    await FirebaseFirestore.instance
        .collection('Round2Finalists')
        .doc(categoryId)
        .update({'isLocked': true, 'lockedAt': FieldValue.serverTimestamp()});
  }

  /// After locking finalists, marks all OTHER selections in the category
  /// as [isActive: false] so they are excluded from voting displays.
  /// [finalistIds] — selection IDs included in Round 2.
  Future<void> closeNonFinalistSelections(
      String categoryId, List<String> finalistIds) async {
    final db    = FirebaseFirestore.instance;
    final snap  = await db
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .get();

    final batch = db.batch();
    for (final doc in snap.docs) {
      final isFinalist = finalistIds.contains(doc.id);
      batch.update(doc.reference, {'isActive': isFinalist});
    }
    await batch.commit();
  }

  /// Returns a stream that emits [true] whenever at least one category
  /// has its finalists locked (used to disable Event Type in Event Setup).
  Stream<bool> getAnyFinalistsLockedStream() {
    return FirebaseFirestore.instance
        .collection('Round2Finalists')
        .snapshots()
        .map((snap) => snap.docs.any((d) => (d.data()['isLocked'] as bool?) == true));
  }

  Future<Map<String, dynamic>?> getFinalists(String categoryId) async {
    final snap = await FirebaseFirestore.instance
        .collection('Round2Finalists').doc(categoryId).get();
    return snap.exists ? snap.data() : null;
  }

  Stream<DocumentSnapshot> getFinalistsStream(String categoryId) {
    return FirebaseFirestore.instance
        .collection('Round2Finalists').doc(categoryId).snapshots();
  }

  /// Returns a ranked list of finalists for [categoryId] with their judge
  /// scores calculated from Round2Candidates, plus a per-judge breakdown.
  /// Each item:
  ///   {id, name, selectionCode, totalPoints, judgeCount, avgScore,
  ///    judgeScores: [{judgeName, points}]}
  /// Sorted by avgScore descending (highest first).
  Future<List<Map<String, dynamic>>> getRound2CategoryScores(
      String categoryId) async {
    // 1. Get the locked finalist list
    final finSnap = await FirebaseFirestore.instance
        .collection('Round2Finalists').doc(categoryId).get();
    if (!finSnap.exists) return [];

    final data = finSnap.data();
    final selections = (data?['selections'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (selections.isEmpty) return [];

    // 2. Fetch per-judge breakdown from Round2JudgeScores
    final judgeBreakdown = await getJudgeScoreBreakdown(categoryId);

    // 3. Fetch aggregate scores from Round2Candidates for each finalist
    final results = await Future.wait(selections.map((sel) async {
      final id = sel['id'] as String;
      final scoreSnap = await FirebaseFirestore.instance
          .collection('Round2Candidates').doc(id).get();

      final int totalPoints = scoreSnap.exists
          ? (scoreSnap.data()?['totalPoints'] as num?)?.toInt() ?? 0
          : 0;
      final int judgeCount = scoreSnap.exists
          ? (scoreSnap.data()?['judgeCount'] as num?)?.toInt() ?? 0
          : 0;
      final double avgScore =
          judgeCount > 0 ? totalPoints / judgeCount : 0.0;

      // Build per-judge attribution for this candidate
      final judgeScores = judgeBreakdown
          .where((j) => (j['scores'] as Map).containsKey(id))
          .map((j) => <String, dynamic>{
                'judgeName': j['judgeName'],
                'points':    (j['scores'][id] as num?)?.toInt() ?? 0,
              })
          .toList()
        ..sort((a, b) =>
            (b['points'] as int).compareTo(a['points'] as int));

      return <String, dynamic>{
        'id':            id,
        'name':          sel['name']          ?? '',
        'selectionCode': sel['selectionCode'] ?? '',
        'totalPoints':   totalPoints,
        'judgeCount':    judgeCount,
        'avgScore':      avgScore,
        'judgeScores':   judgeScores,
      };
    }));

    // 4. Sort by average score (highest first)
    results.sort((a, b) =>
        (b['avgScore'] as double).compareTo(a['avgScore'] as double));
    return results;
  }

  /// Fetches the judge's display name from the Judges collection.
  /// Falls back to the Users collection, then empty string.
  Future<String> getJudgeName(String uid) async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('Judges').doc(uid).get();
      if (snap.exists) {
        final n = snap.data()?['name'] as String?;
        if (n != null && n.isNotEmpty) return n;
      }
      // Fallback: check Users collection
      final uSnap = await FirebaseFirestore.instance
          .collection('Users').doc(uid).get();
      return (uSnap.data()?['name'] as String?) ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Returns all judge score submissions for [categoryId].
  /// Each item: {judgeId, judgeName, scores: Map<candidateId, points>}
  Future<List<Map<String, dynamic>>> getJudgeScoreBreakdown(
      String categoryId) async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('Round2JudgeScores')
          .doc(categoryId)
          .collection('Judges')
          .get();
      return snap.docs.map((d) => <String, dynamic>{
        'judgeId':   d.id,
        'judgeName': (d.data()['judgeName'] as String?)
            ?.isNotEmpty == true
            ? d.data()['judgeName'] as String
            : d.id,
        'scores': Map<String, dynamic>.from(
            (d.data()['scores'] as Map<dynamic, dynamic>?) ?? {}),
      }).toList();
    } catch (_) {
      return [];
    }
  }


  Future<bool> hasAlreadyVotedRound2(String userId, String categoryId) async {
    final snap = await FirebaseFirestore.instance
        .collection('Round2VoteList')
        .doc(userId)
        .collection('Vote')
        .where('CategoryId', isEqualTo: categoryId)
        .get();
    return snap.docs.isNotEmpty;
  }

  /// Commits a Round 2 voter vote in an atomic Firestore transaction to prevent
  /// secret-code double-spending, then triggers score recalculation.
  Future<void> commitRound2Vote({
    required String userId,
    required String secretCode,
    required String categoryId,
    required String selectionId,
    required Map<String, dynamic> voteData,
  }) async {
    final db = FirebaseFirestore.instance;
    final codeRef = db.collection('GenerateCode').doc(secretCode);
    final r2ParentRef = db.collection('Round2VoteList').doc(userId);
    final r2VoteRef = r2ParentRef.collection('Vote').doc();

    await db.runTransaction((tx) async {
      // 1. Atomically verify the secret code is still redeemable ('Done')
      final codeSnap = await tx.get(codeRef);
      _assertSecretCodeRedeemable(codeSnap);

      // 2. Mark secret code as used
      tx.update(codeRef, {'Status': 'Voted'});

      // 3. Create/update parent Round2VoteList/{userId} document.
      tx.set(r2ParentRef, {'userId': userId}, SetOptions(merge: true));

      // 4. Save the Round 2 vote record
      tx.set(r2VoteRef, voteData);
    });

    // 5. Recalculate combined score (judge avg + r1 votes + r2 votes)
    await recalculateRound2Score(categoryId, selectionId);
  }

  Future<void> saveRound2Vote(
      String userId, Map<String, dynamic> voteData) async {
    await FirebaseFirestore.instance
        .collection('Round2VoteList')
        .doc(userId)
        .collection('Vote')
        .add(voteData);
    await recalculateRound2Score(
      voteData['CategoryId']  as String,
      voteData['SelectionId'] as String,
    );
  }

  // ── ROUND 2 — Judge Scores ────────────────────────────────────────────────

  Future<void> submitJudgeScores(String judgeId, String judgeName,
      String categoryId, Map<String, int> scores) async {
    await FirebaseFirestore.instance
        .collection('Round2JudgeScores')
        .doc(categoryId)
        .collection('Judges')
        .doc(judgeId)
        .set({
      'judgeId':     judgeId,
      'judgeName':   judgeName,
      'scores':      scores,
      'isSubmitted': true,
      'submittedAt': FieldValue.serverTimestamp(),
    });
    for (final selId in scores.keys) {
      await recalculateRound2Score(categoryId, selId);
    }
  }

  Future<Map<String, dynamic>?> getJudgeScores(
      String judgeId, String categoryId) async {
    final snap = await FirebaseFirestore.instance
        .collection('Round2JudgeScores')
        .doc(categoryId)
        .collection('Judges')
        .doc(judgeId)
        .get();
    return snap.exists ? snap.data() : null;
  }

  Stream<QuerySnapshot> getJudgeScoresStream(String categoryId) {
    return FirebaseFirestore.instance
        .collection('Round2JudgeScores')
        .doc(categoryId)
        .collection('Judges')
        .snapshots();
  }

  // ── ROUND 2 — Score Calculation ───────────────────────────────────────────
  //
  // Formula:  totalScore = r1Votes + r2Votes + (judgeScoreSum / judgeCount)
  //
  // Example:  r1=150, r2=200, 5 judges total 400pts
  //           judgeAvg = 400/5 = 80
  //           total    = 150 + 200 + 80 = 430

  Future<void> recalculateRound2Score(
      String categoryId, String selectionId) async {
    final db = FirebaseFirestore.instance;

    // 1. R1 votes from Selections.Votes field
    final selSnap = await db
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId)
        .get();
    final r1Votes = (selSnap.data()?['Votes'] ?? 0) as int;

    // 2. R2 votes — collectionGroup query across all users' Vote subcollections.
    //    Filtered to Round==2 so Round 1 VoteList entries are excluded.
    //    This replaces the previous N+1 per-user scan that required the parent
    //    Round2VoteList/{userId} document to exist (it didn't).
    final r2Snap = await db
        .collectionGroup('Vote')
        .where('Round',       isEqualTo: 2)
        .where('CategoryId',  isEqualTo: categoryId)
        .where('SelectionId', isEqualTo: selectionId)
        .get();
    final r2Votes = r2Snap.docs.length;

    // 3. Judge scores sum & avg
    final judgeSnap = await db
        .collection('Round2JudgeScores')
        .doc(categoryId)
        .collection('Judges')
        .get();
    double judgeSum   = 0;
    int    judgeCount = 0;
    for (final jDoc in judgeSnap.docs) {
      final scores = jDoc.data()['scores'] as Map<String, dynamic>? ?? {};
      if (scores.containsKey(selectionId)) {
        judgeSum += (scores[selectionId] as num).toDouble();
        judgeCount++;
      }
    }
    final judgeAvg   = judgeCount > 0 ? judgeSum / judgeCount : 0.0;
    final totalScore = r1Votes + r2Votes + judgeAvg;

    // 4. Write Round2Results
    await db
        .collection('Round2Results')
        .doc(categoryId)
        .collection('Selections')
        .doc(selectionId)
        .set({
      'selectionId':   selectionId,
      'selectionName': selSnap.data()?['Name'] ?? '',
      'selectionCode': selSnap.data()?['Code'] ?? '',
      'r1Votes':       r1Votes,
      'r2Votes':       r2Votes,
      'judgeScoreSum': judgeSum,
      'judgeCount':    judgeCount,
      'judgeAvg':      judgeAvg,
      'totalScore':    totalScore,
      'lastUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _reRankCategory(categoryId);
  }

  Future<void> _reRankCategory(String categoryId) async {
    final col = FirebaseFirestore.instance
        .collection('Round2Results')
        .doc(categoryId)
        .collection('Selections');
    final snap  = await col.orderBy('totalScore', descending: true).get();
    final batch = FirebaseFirestore.instance.batch();
    for (int i = 0; i < snap.docs.length; i++) {
      batch.update(snap.docs[i].reference, {'rank': i + 1});
    }
    await batch.commit();
  }

  Stream<QuerySnapshot> getRound2ResultsStream(String categoryId) {
    return FirebaseFirestore.instance
        .collection('Round2Results')
        .doc(categoryId)
        .collection('Selections')
        .orderBy('totalScore', descending: true)
        .snapshots();
  }

  Future<List<Map<String, dynamic>>> getRound2Winners(
      String categoryId, int winnerCount) async {
    final snap = await FirebaseFirestore.instance
        .collection('Round2Results')
        .doc(categoryId)
        .collection('Selections')
        .orderBy('totalScore', descending: true)
        .limit(winnerCount)
        .get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  // ── Terms & Conditions ────────────────────────────────────────────────────────

  /// Returns the stored Terms & Conditions data, or defaults if not yet set.
  /// Result map contains 'header1', 'header2', and 'sections' keys.
  Future<Map<String, dynamic>> getTermsAndConditions() async {
    final doc = await FirebaseFirestore.instance
        .collection('AppSettings')
        .doc('terms')
        .get();
    if (!doc.exists) return {'header1': '', 'header2': '', 'sections': <Map<String, String>>[]};
    final data = doc.data()!;
    final rawSections = data['sections'] as List<dynamic>? ?? [];
    return {
      'header1':  (data['header1']  ?? '') as String,
      'header2':  (data['header2']  ?? '') as String,
      'sections': rawSections
          .map((e) => {
                'title':   (e['title']   ?? '') as String,
                'content': (e['content'] ?? '') as String,
              })
          .toList(),
    };
  }

  /// Saves (creates or overwrites) the Terms & Conditions data.
  Future<void> saveTermsAndConditions({
    required String header1,
    required String header2,
    required List<Map<String, String>> sections,
  }) async {
    await FirebaseFirestore.instance
        .collection('AppSettings')
        .doc('terms')
        .set({
      'header1':   header1,
      'header2':   header2,
      'sections':  sections,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }


  /// Reads all selections for [categoryId] ranked by Round 1 vote count.
  /// Used in Winner Result Manager (one_round events or R1 column).
  /// Returns [{id, name, code, votes}]
  Future<List<Map<String, dynamic>>> getR1CategoryScores(
      String categoryId) async {
    final snap = await FirebaseFirestore.instance
        .collection('Categories')
        .doc(categoryId)
        .collection('Selections')
        .orderBy('Votes', descending: true)
        .get();
    return snap.docs.map((d) => <String, dynamic>{
      'id':    d.id,
      'name':  (d.data()['Name']  as String?) ?? '',
      'code':  (d.data()['Code']  as String?) ?? '',
      'votes': (d.data()['Votes'] as num?)?.toInt() ?? 0,
    }).toList();
  }
  /// Returns combined scores for [categoryId] sorted by totalScore descending.
  /// Tier 1: Round2Results (pre-computed on judge submit via new path).
  /// Tier 2: Round2JudgeScores (after attribution feature was added).
  /// Tier 3: Round2Finalists + Round2Candidates + Selections.Votes (original data).
  /// Each item: {id, selectionName, selectionCode, r1Votes, r2Votes, judgeAvg, totalScore}
  Future<List<Map<String, dynamic>>> getCombinedCategoryScores(
      String categoryId) async {
    final db = FirebaseFirestore.instance;

    // ── Tier 1: Round2Results ─────────────────────────────────────────────────
    final resultsSnap = await db
        .collection('Round2Results').doc(categoryId)
        .collection('Selections')
        .orderBy('totalScore', descending: true).get();
    if (resultsSnap.docs.isNotEmpty) {
      return resultsSnap.docs.map((d) => <String, dynamic>{
        'id':            d.id,
        'selectionName': (d.data()['selectionName'] as String?) ?? '',
        'selectionCode': (d.data()['selectionCode'] as String?) ?? '',
        'r1Votes':       (d.data()['r1Votes']    as num?)?.toInt()    ?? 0,
        'r2Votes':       (d.data()['r2Votes']    as num?)?.toInt()    ?? 0,
        'judgeAvg':      (d.data()['judgeAvg']   as num?)?.toDouble() ?? 0.0,
        'totalScore':    (d.data()['totalScore'] as num?)?.toDouble() ?? 0.0,
      }).toList();
    }

    // ── Tier 2: Round2JudgeScores (attribution path) ─────────────────────────
    final judgesSnap = await db
        .collection('Round2JudgeScores').doc(categoryId)
        .collection('Judges').get();
    if (judgesSnap.docs.isNotEmpty) {
      final Map<String, List<double>> bySelection = {};
      for (final jDoc in judgesSnap.docs) {
        final scores = jDoc.data()['scores'] as Map<String, dynamic>? ?? {};
        for (final e in scores.entries) {
          bySelection.putIfAbsent(e.key, () => []);
          bySelection[e.key]!.add((e.value as num).toDouble());
        }
      }
      if (bySelection.isNotEmpty) {
        final results = <Map<String, dynamic>>[];
        for (final entry in bySelection.entries) {
          final selId    = entry.key;
          final pts      = entry.value;
          final judgeAvg = pts.isEmpty ? 0.0 : pts.reduce((a, b) => a + b) / pts.length;
          final selSnap  = await db.collection('Categories').doc(categoryId)
              .collection('Selections').doc(selId).get();
          final r1Votes  = selSnap.exists ? (selSnap.data()?['Votes'] as num?)?.toInt() ?? 0 : 0;
          final name     = selSnap.exists ? (selSnap.data()?['Name']  as String?) ?? '' : selId;
          final code     = selSnap.exists ? (selSnap.data()?['Code']  as String?) ?? '' : '';
          results.add({
            'id': selId, 'selectionName': name, 'selectionCode': code,
            'r1Votes': r1Votes, 'r2Votes': 0,
            'judgeAvg': judgeAvg, 'totalScore': r1Votes + judgeAvg,
          });
        }
        results.sort((a, b) => (b['totalScore'] as double).compareTo(a['totalScore'] as double));
        return results;
      }
    }

    // ── Tier 3: Round2Finalists + Round2Candidates (original data path) ───────
    final finSnap = await db.collection('Round2Finalists').doc(categoryId).get();
    if (!finSnap.exists) return [];
    final selections = (finSnap.data()?['selections'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (selections.isEmpty) return [];

    final results = await Future.wait(selections.map((sel) async {
      final selId      = sel['id'] as String;
      final name       = sel['name'] as String? ?? '';
      final code       = sel['selectionCode'] as String? ?? '';

      // Judge aggregate from Round2Candidates
      final candSnap   = await db.collection('Round2Candidates').doc(selId).get();
      final totalPts   = (candSnap.data()?['totalPoints'] as num?)?.toDouble() ?? 0.0;
      final judgeCount = (candSnap.data()?['judgeCount']  as num?)?.toInt()    ?? 0;
      final judgeAvg   = judgeCount > 0 ? totalPts / judgeCount : 0.0;

      // R1 votes from Selections
      final selSnap    = await db.collection('Categories').doc(categoryId)
          .collection('Selections').doc(selId).get();
      final r1Votes    = selSnap.exists ? (selSnap.data()?['Votes'] as num?)?.toInt() ?? 0 : 0;

      return <String, dynamic>{
        'id': selId, 'selectionName': name, 'selectionCode': code,
        'r1Votes': r1Votes, 'r2Votes': 0,
        'judgeAvg': judgeAvg, 'totalScore': r1Votes + judgeAvg,
      };
    }));

    results.sort((a, b) => (b['totalScore'] as double).compareTo(a['totalScore'] as double));
    return results;
  }
}


