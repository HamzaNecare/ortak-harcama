enum MemberRole {
  owner,
  member;

  static MemberRole fromApi(String value) => value == 'OWNER' ? owner : member;
}

class GroupSummary {
  const GroupSummary({
    required this.id,
    required this.name,
    required this.memberCount,
    required this.myRole,
    this.myNetKurus = 0,
  });

  final String id;
  final String name;
  final int memberCount;
  final MemberRole myRole;

  /// Pozitif: alacaklı, negatif: borçlu.
  final int myNetKurus;

  factory GroupSummary.fromJson(Map<String, dynamic> json) => GroupSummary(
        id: json['id'] as String,
        name: json['name'] as String,
        memberCount: json['member_count'] as int,
        myRole: MemberRole.fromApi(json['my_role'] as String),
        myNetKurus: json['my_net_kurus'] as int,
      );
}

class GroupMember {
  const GroupMember({required this.userId, required this.name, required this.role});

  final String userId;
  final String name;
  final MemberRole role;

  factory GroupMember.fromJson(Map<String, dynamic> json) => GroupMember(
        userId: json['user_id'] as String,
        name: json['name'] as String,
        role: MemberRole.fromApi(json['role'] as String),
      );
}

class GroupDetail {
  const GroupDetail({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.members,
  });

  final String id;
  final String name;
  final String inviteCode;
  final List<GroupMember> members;

  factory GroupDetail.fromJson(Map<String, dynamic> json) => GroupDetail(
        id: json['id'] as String,
        name: json['name'] as String,
        inviteCode: json['invite_code'] as String,
        members: (json['members'] as List)
            .map((m) => GroupMember.fromJson(m as Map<String, dynamic>))
            .toList(),
      );
}
