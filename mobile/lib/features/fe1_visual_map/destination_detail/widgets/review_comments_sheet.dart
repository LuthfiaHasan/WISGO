import 'package:flutter/material.dart';
import 'package:rancakin_mobile/core/localization/app_locale.dart';
import '../../../../core/network/api_config.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/auth_guard_dialog.dart';
import '../../../../core/widgets/wisgo_bottom_sheet_shell.dart';
import '../../../fair_price/data/models/fair_price_tariff_model.dart';

/// Bottom sheet daftar & input komentar balasan untuk satu ulasan destinasi.
class ReviewCommentsSheet extends StatefulWidget {
  final UserReview review;
  final ValueChanged<int> onCommentCountChanged;

  const ReviewCommentsSheet({
    super.key,
    required this.review,
    required this.onCommentCountChanged,
  });

  @override
  State<ReviewCommentsSheet> createState() => _ReviewCommentsSheetState();
}

class _ReviewCommentsSheetState extends State<ReviewCommentsSheet> {
  static const int _pageSize = 20;
  static const int _minChars = 3;
  static const int _maxChars = 500;

  final TextEditingController _inputController = TextEditingController();
  final List<ReviewCommentItem> _comments = <ReviewCommentItem>[];
  final Set<String> _deletingIds = <String>{};

  int _totalComments = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isSubmitting = false;
  String? _loadError;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    _totalComments = widget.review.commentCount;
    _fetchComments(reset: true);
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  bool _canDeleteComment(ReviewCommentItem item) {
    if (!ApiConfig.isAuthenticated) return false;
    final uid = ApiConfig.currentUserId.trim();
    if (uid.isNotEmpty && item.userId == uid) return true;
    final role = ApiConfig.currentUserRole.trim().toLowerCase();
    return role == 'admin_dispar' ||
        role == 'pokdarwis' ||
        role == 'admin_utama' ||
        role == 'admin';
  }

  String? _roleBadgeLabel(String role) {
    switch (role.trim().toLowerCase()) {
      case 'admin_dispar':
      case 'admin_utama':
      case 'admin':
        return 'Admin Dispar';
      case 'pokdarwis':
        return 'Pokdarwis';
      case 'vendor':
      case 'partner':
        return 'Mitra';
      default:
        return null;
    }
  }

  Future<void> _fetchComments({required bool reset}) async {
    if (!mounted) return;
    if (reset) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    } else {
      if (_isLoadingMore || _comments.length >= _totalComments) return;
      setState(() => _isLoadingMore = true);
    }

    final offset = reset ? 0 : _comments.length;
    final res = await ApiService.getReviewComments(
      reviewId: widget.review.id,
      limit: _pageSize,
      offset: offset,
    );
    if (!mounted) return;

    if (res.isSuccess && res.data is Map<String, dynamic>) {
      final data = res.data as Map<String, dynamic>;
      final rawList = data['comments'];
      final parsed = rawList is List
          ? [
              for (final item in rawList)
                if (item is Map<String, dynamic>)
                  ReviewCommentItem.fromJson(item),
            ]
          : <ReviewCommentItem>[];
      final total = (data['total_comments'] as num?)?.toInt() ??
          (reset ? parsed.length : _totalComments);

      setState(() {
        if (reset) {
          _comments
            ..clear()
            ..addAll(parsed);
        } else {
          final seen = _comments.map((c) => c.id).toSet();
          for (final item in parsed) {
            if (seen.add(item.id)) _comments.add(item);
          }
        }
        _totalComments = total;
        _isLoading = false;
        _isLoadingMore = false;
        _loadError = null;
      });
      widget.onCommentCountChanged(_totalComments);
    } else {
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
        if (reset) {
          _loadError = res.message.isNotEmpty
              ? res.message
              : AppLocale.tr(
                  'Gagal memuat balasan ulasan.',
                  'Failed to load review replies.',
                );
        }
      });
    }
  }

  Future<void> _submitComment() async {
    if (_isSubmitting) return;
    final trimmed = _inputController.text.trim();
    final runeLen = trimmed.runes.length;
    if (runeLen < _minChars) {
      setState(() {
        _inputError = AppLocale.tr(
          'Komentar balasan minimal $_minChars karakter.',
          'Reply must be at least $_minChars characters.',
        );
      });
      return;
    }
    if (runeLen > _maxChars) {
      setState(() {
        _inputError = AppLocale.tr(
          'Komentar balasan maksimal $_maxChars karakter.',
          'Reply must be at most $_maxChars characters.',
        );
      });
      return;
    }

    AuthGuard.check(
      context,
      featureName: AppLocale.tr('Balas Ulasan', 'Reply to Review'),
      onAuthenticated: () async {
        if (!mounted) return;
        setState(() {
          _isSubmitting = true;
          _inputError = null;
        });
        final res = await ApiService.createReviewComment(
          reviewId: widget.review.id,
          content: trimmed,
        );
        if (!mounted) return;
        if (res.isSuccess && res.data is Map<String, dynamic>) {
          final data = res.data as Map<String, dynamic>;
          final rawComment = data['comment'];
          final nextTotal =
              (data['total_comments'] as num?)?.toInt() ?? (_totalComments + 1);
          setState(() {
            if (rawComment is Map<String, dynamic>) {
              _comments.insert(0, ReviewCommentItem.fromJson(rawComment));
            }
            _totalComments = nextTotal;
            _inputController.clear();
            _isSubmitting = false;
            _inputError = null;
          });
          widget.onCommentCountChanged(_totalComments);
        } else {
          setState(() {
            _isSubmitting = false;
            _inputError = res.message.isNotEmpty
                ? res.message
                : AppLocale.tr(
                    'Gagal mengirim balasan. Coba lagi.',
                    'Failed to post reply. Please try again.',
                  );
          });
        }
      },
    );
  }

  Future<void> _deleteComment(ReviewCommentItem item) async {
    if (_deletingIds.contains(item.id)) return;
    setState(() => _deletingIds.add(item.id));
    final res = await ApiService.deleteReviewComment(
      reviewId: widget.review.id,
      commentId: item.id,
    );
    if (!mounted) return;
    if (res.isSuccess) {
      final data = res.data is Map<String, dynamic>
          ? res.data as Map<String, dynamic>
          : const <String, dynamic>{};
      final nextTotal = (data['total_comments'] as num?)?.toInt() ??
          (_totalComments > 0 ? _totalComments - 1 : 0);
      setState(() {
        _deletingIds.remove(item.id);
        _comments.removeWhere((c) => c.id == item.id);
        _totalComments = nextTotal;
      });
      widget.onCommentCountChanged(_totalComments);
    } else {
      setState(() => _deletingIds.remove(item.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.terracotta,
          behavior: SnackBarBehavior.floating,
          content: Text(
            res.message.isNotEmpty
                ? res.message
                : AppLocale.tr(
                    'Gagal menghapus komentar balasan.',
                    'Failed to delete reply.',
                  ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxBodyHeight = MediaQuery.sizeOf(context).height * 0.56;
    final currentRunes = _inputController.text.trim().runes.length;

    return WisgoBottomSheetShell(
      title: AppLocale.tr(
        'Balasan Ulasan ($_totalComments)',
        'Review Replies ($_totalComments)',
      ),
      subtitle: AppLocale.tr(
        'Ulasan dari ${widget.review.author}',
        'Review by ${widget.review.author}',
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Kutipan singkat ulasan induk
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.creamSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.warmBorder),
            ),
            child: Text(
              '"${widget.review.comment}"',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.muted,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Daftar balasan
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: 120,
              maxHeight: maxBodyHeight,
            ),
            child: _buildCommentsBody(),
          ),
          const SizedBox(height: 12),

          // Form kirim balasan
          if (_inputError != null) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                _inputError!,
                key: const Key('txt_comment_input_error'),
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.terracotta,
                ),
              ),
            ),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('input_review_comment'),
                  controller: _inputController,
                  minLines: 1,
                  maxLines: 3,
                  maxLength: _maxChars,
                  textInputAction: TextInputAction.send,
                  onChanged: (_) {
                    if (_inputError != null) {
                      setState(() => _inputError = null);
                    } else {
                      setState(() {});
                    }
                  },
                  onSubmitted: (_) => _submitComment(),
                  style: const TextStyle(fontSize: 13, color: AppColors.ink),
                  decoration: InputDecoration(
                    hintText: AppLocale.tr(
                      'Tulis balasan atau pertanyaan (min. 3 karakter)...',
                      'Write a reply or question (min. 3 chars)...',
                    ),
                    hintStyle: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                    counterText: '$currentRunes/$_maxChars',
                    counterStyle: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.muted,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.warmBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.warmBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          const BorderSide(color: AppColors.forest, width: 1.4),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: SizedBox(
                  height: 44,
                  width: 44,
                  child: ElevatedButton(
                    key: const Key('btn_submit_review_comment'),
                    onPressed: _isSubmitting ? null : _submitComment,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.cream,
                      padding: EdgeInsets.zero,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.cream,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCommentsBody() {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: AppColors.forest,
          ),
        ),
      );
    }

    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _loadError!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _fetchComments(reset: true),
              child: Text(AppLocale.tr('Coba Lagi', 'Try Again')),
            ),
          ],
        ),
      );
    }

    if (_comments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 28,
                color: AppColors.muted,
              ),
              const SizedBox(height: 8),
              Text(
                AppLocale.tr(
                  'Belum ada balasan pada ulasan ini.',
                  'No replies on this review yet.',
                ),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                AppLocale.tr(
                  'Jadilah yang pertama bertanya atau menanggapi.',
                  'Be the first to ask or respond.',
                ),
                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
      );
    }

    final hasMore = _comments.length < _totalComments;
    return ListView.separated(
      shrinkWrap: true,
      itemCount: _comments.length + (hasMore ? 1 : 0),
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index >= _comments.length) {
          return Center(
            child: TextButton(
              onPressed: _isLoadingMore
                  ? null
                  : () => _fetchComments(reset: false),
              child: _isLoadingMore
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      AppLocale.tr(
                        'Muat balasan sebelumnya',
                        'Load more replies',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.forest,
                      ),
                    ),
            ),
          );
        }

        final item = _comments[index];
        final roleBadge = _roleBadgeLabel(item.userRole);
        final canDelete = _canDeleteComment(item);
        final isDeleting = _deletingIds.contains(item.id);
        final initial = item.userName.trim().isNotEmpty
            ? item.userName.trim().substring(0, 1).toUpperCase()
            : 'W';

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.warmBorder),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: AppColors.forest,
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.cream,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        if (roleBadge != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.forest.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              roleBadge,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        Text(
                          item.timeAgo,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.content,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: Color(0xFF374151),
                      ),
                    ),
                  ],
                ),
              ),
              if (canDelete)
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    key: Key('btn_delete_comment_${item.id}'),
                    padding: EdgeInsets.zero,
                    tooltip: AppLocale.tr('Hapus balasan', 'Delete reply'),
                    onPressed: isDeleting ? null : () => _deleteComment(item),
                    icon: isDeleting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 1.8),
                          )
                        : const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: AppColors.terracotta,
                          ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
