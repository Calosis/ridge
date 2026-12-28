import 'dart:convert';

import 'brightspace_json.dart';

DateTime? _date(dynamic value) => DateTime.tryParse(value?.toString() ?? '');

String learningRichText(dynamic value) {
  if (value is! Map) return '';
  if (value['Html'] is String && (value['Html'] as String).isNotEmpty) {
    return value['Html'] as String;
  }

  return const HtmlEscape()
      .convert(value['Text']?.toString() ?? '')
      .replaceAll('\n', '<br>');
}

class LearningFile {
  LearningFile.fromJson(Map<String, dynamic> json)
    : id = brightspaceId(json['FileId']),
      name = json['FileName'] as String? ?? 'Attachment',
      size = ((json['Size'] ?? json['FileSize']) as num?)?.toInt();

  final String id;
  final String name;
  final int? size;
}

class AmathubaAssignment {
  AmathubaAssignment.fromJson(Map<String, dynamic> json)
    : id = brightspaceId(json['Id']),
      name = json['Name'] as String? ?? 'Assignment',
      instructions = learningRichText(json['CustomInstructions']),
      start = _date((json['Availability'] as Map?)?['StartDate']),
      close = _date((json['Availability'] as Map?)?['EndDate']),
      due = _date(json['DueDate']),
      group =
          json['GroupTypeId'] != null || json['DropboxType']?.toString() == '1',
      denominator = (json['Assessment'] as Map?)?['ScoreDenominator'] as num?,
      files = brightspaceRows(json['Attachments'] ?? [])
          .map(LearningFile.fromJson)
          .toList();

  final String id;
  final String name;
  final String instructions;
  final DateTime? start;
  final DateTime? close;
  final DateTime? due;
  final bool group;
  final num? denominator;
  final List<LearningFile> files;
}

class AmathubaSubmission {
  AmathubaSubmission.fromJson(Map<String, dynamic> json)
    : id = brightspaceId(json['Id']),
      date = _date(json['SubmissionDate']),
      author = (json['SubmittedBy'] as Map?)?['DisplayName'] as String? ?? '',
      comment = learningRichText(json['Comment']),
      files = brightspaceRows(json['Files'] ?? [])
          .map(LearningFile.fromJson)
          .toList();

  final String id;
  final String author;
  final String comment;
  final DateTime? date;
  final List<LearningFile> files;
}

class AmathubaAssignmentRecord {
  AmathubaAssignmentRecord.fromJson(Map<String, dynamic> json)
    : entityId = brightspaceId(brightspaceObject(json['Entity'])['EntityId']),
      entityType = brightspaceObject(json['Entity'])['EntityType'] == 'Group'
          ? 'group'
          : 'user',
      status = int.tryParse('${json['Status']}'),
      feedback = learningRichText((json['Feedback'] as Map?)?['Feedback']),
      score = (json['Feedback'] as Map?)?['Score'] as num?,
      feedbackFiles = brightspaceRows(
        (json['Feedback'] as Map?)?['Files'] ?? [],
      ).map(LearningFile.fromJson).toList(),
      submissions = brightspaceRows(json['Submissions'] ?? [])
          .map(AmathubaSubmission.fromJson)
          .toList(),
      completed = _date(json['CompletionDate']);

  final String entityId;
  final String entityType;
  final String feedback;
  final int? status;
  final num? score;
  final DateTime? completed;
  final List<LearningFile> feedbackFiles;
  final List<AmathubaSubmission> submissions;

  // Completion can also be date-based, observed, or set manually. It is not a
  // submission receipt. Published feedback alone does not prove submission.
  bool get submitted => submissions.isNotEmpty || status == 1;
}

class AmathubaDiscussion {
  AmathubaDiscussion.fromJson(
    Map<String, dynamic> json, {
    required bool isTopic,
  }) : id = brightspaceId(json[isTopic ? 'TopicId' : 'ForumId']),
       name = json['Name'] as String? ?? 'Discussion',
       description = learningRichText(json['Description']),
       start = _date(json['StartDate']),
       end = _date(json['EndDate']),
       postStart = _date(json['PostStartDate']),
       postEnd = _date(json['PostEndDate']),
       locked = json['IsLocked'] == true,
       approval = json['RequiresApproval'] == true,
       mustPost = json['MustPostToParticipate'] == true,
       group = json['GroupTypeId'] != null;

  final String id;
  final String name;
  final String description;
  final bool locked;
  final bool approval;
  final bool mustPost;
  final bool group;
  final DateTime? start;
  final DateTime? end;
  final DateTime? postStart;
  final DateTime? postEnd;

  bool canPost(DateTime now) =>
      !locked &&
      (postStart == null || !now.isBefore(postStart!)) &&
      (postEnd == null || now.isBefore(postEnd!)) &&
      // Availability restrictions may still permit reading outside the window,
      // but all availability types prevent participation.
      (start == null || !now.isBefore(start!)) &&
      (end == null || now.isBefore(end!));
}

class AmathubaDiscussionPost {
  AmathubaDiscussionPost.fromJson(Map<String, dynamic> json)
    : id = brightspaceId(json['PostId']),
      parentId = json['ParentPostId'] == null
          ? null
          : brightspaceId(json['ParentPostId']),
      threadId = brightspaceId(json['ThreadId']),
      subject = json['Subject'] as String? ?? 'Post',
      message = json['IsDeleted'] == true
          ? ''
          : learningRichText(json['Message']),
      author = json['IsAnonymous'] == true
          ? 'Anonymous'
          : json['PostingUserDisplayName'] as String? ??
                'Someone in this course',
      authorId = json['IsAnonymous'] == true || json['IsDeleted'] == true
          ? null
          : _optionalAuthorId(json['PostingUserId']),
      date = _date(json['DatePosted']),
      deleted = json['IsDeleted'] == true,
      approval = json['RequiresApproval'] == true,
      answered = switch (json['ReplyPostIds']) {
        final List direct => direct.isNotEmpty,
        _ => null,
      };

  final String id;
  final String threadId;
  final String subject;
  final String message;
  final String author;
  final String? parentId;
  final String? authorId;
  final DateTime? date;
  final bool deleted;
  final bool approval;

  /// Whether anybody has answered this post. Null when Amathuba doesn't say.
  ///
  /// Not how many: Amathuba lists only the direct answers here, so the number
  /// is another one than that of the replies in the thread.
  final bool? answered;

  static String? _optionalAuthorId(Object? value) {
    final id = value?.toString();
    return id != null && RegExp(r'^[1-9][0-9]*$').hasMatch(id) ? id : null;
  }
}

typedef DiscussionPostPage = ({
  List<AmathubaDiscussionPost> items,
  bool hasMore,
});

class AmathubaGroupCategory {
  AmathubaGroupCategory.fromJson(Map<String, dynamic> json)
    : id = brightspaceId(json['GroupCategoryId']),
      name = json['Name'] as String? ?? 'Group category',
      style = int.tryParse('${json['EnrollmentStyle']}'),
      start = _date(json['SelfEnrollmentStartDate']),
      end = _date(json['SelfEnrollmentExpiryDate']),
      places = switch (json['MaxUsersPerGroup']) {
        final num most when most > 0 => most.toInt(),
        _ => null,
      };

  final String id;
  final String name;
  final int? style;
  final DateTime? start;
  final DateTime? end;

  /// How many people fit in each group. Null when Amathuba doesn't say.
  final int? places;

  bool canSelfEnroll(DateTime now) =>
      {3, 4, 5}.contains(style) &&
      (start == null || !now.isBefore(start!)) &&
      (end == null || now.isBefore(end!));
}

class AmathubaGroup {
  AmathubaGroup.fromJson(Map<String, dynamic> json)
    : id = brightspaceId(json['GroupId']),
      categoryId = brightspaceId(json['GroupCategoryId']),
      name = json['Name'] as String? ?? 'Group',
      category = json['GroupCategoryName'] as String? ?? 'Groups',
      description = learningRichText(json['Description']),
      members = (json['MemberCount'] as num?)?.toInt(),
      full = json['IsFull'] == true;

  final String id;
  final String categoryId;
  final String name;
  final String category;
  final String description;
  final int? members;
  final bool full;
}

typedef AmathubaGroupList = ({
  List<AmathubaGroup> mine,
  List<AmathubaGroup> available,
  Map<String, AmathubaGroupCategory> categories,
  String? availableError,
  String? categoryError,
});
