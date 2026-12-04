import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import '../../core/routes/app_routes.dart';
import '../../core/routes/conversation_route.dart';
import '../../data/attachment_cache.dart';
import '../../data/session_store.dart';

/// "Saved messages": what I bookmarked in any chat, newest saved first, from
/// SQLite; the server's pages (`msg.saved`) fill it in when online.
class SavedController extends GetxController {
  SavedController({
    required this.marks,
    required this.conversations,
    required this.tickets,
    required this.store,
    required this.socket,
    this.attachmentCache,
    this.open,
  });

  final MarksRepository marks;
  final ConversationRepository conversations;
  final TicketRepository tickets;
  final SessionStore store;
  final SocketService socket;

  /// For pictures already on the phone; null shows their icon.
  final AttachmentCache? attachmentCache;

  /// Replaces opening a chat (tests, samples).
  final void Function(String convId, String msgId)? open;

  final viewState = AppViewState.loading.obs;
  final entries = <SavedEntry>[].obs;
  final hasMore = false.obs;
  final isLoadingMore = false.obs;
  final query = ''.obs;
  final search = TextEditingController();

  /// Pictures found on the phone, by their address.
  final thumbs = <String, ImageProvider>{}.obs;

  /// How far into the server's list the pages have come.
  int _offset = 0;
  bool _hasFailed = false;
  Worker? _worker;
  Worker? _online;
  StreamSubscription<String>? _notices;

  @override
  void onInit() {
    super.onInit();
    _worker = ever(marks.revision, (_) => fireAndLog('saved', _readLocal));
    _online = ever(socket.connection, (state) {
      if (state == SocketState.online) fireAndLog('saved', refreshList);
    });
    _notices = marks.notices.listen(
      AppNotices.info,
      onError: streamOnError('saved'),
    );
    fireAndLog('saved', _start);
  }

  @override
  void onClose() {
    _worker?.dispose();
    _online?.dispose();
    _notices?.cancel();
    search.dispose();
    super.onClose();
  }

  Future<void> _start() async {
    await marks.load();
    await _readLocal();
    await refreshList();
  }

  Future<void> _readLocal() async {
    try {
      final list = await marks.savedList();
      if (isClosed) return;
      entries.assignAll(list);
      for (final e in list) {
        await _findThumb(e);
      }
    } catch (e, st) {
      AppLog.e('saved', e, st, 'read saved');
      _hasFailed = true;
    }
    _applyState();
  }

  Future<void> _findThumb(SavedEntry e) async {
    final cache = attachmentCache;
    final tag = previewOf(e).image;
    if (cache == null || tag == null || tag.isEncrypted || tag.isUnreadable) {
      return;
    }
    if (thumbs.containsKey(tag.url)) return;
    try {
      final file = await cache.cached(tag);
      if (file != null && !isClosed) thumbs[tag.url] = FileImage(file);
    } catch (err, st) {
      AppLog.e('saved', err, st, 'saved picture');
    }
  }

  /// The first server page again.
  Future<void> refreshList() async {
    if (!socket.isOnline) {
      _applyState();
      return;
    }
    if (entries.isEmpty) viewState.value = AppViewState.loading;
    final page = await marks.refreshSavedPage(0);
    if (isClosed) return;
    _hasFailed = page == null;
    if (page != null) {
      _offset = page.count;
      hasMore.value = page.count > 0 && page.count < page.total;
    }
    await _readLocal();
  }

  Future<void> loadMore() async {
    if (isLoadingMore.value || !hasMore.value) return;
    isLoadingMore.value = true;
    try {
      final page = await marks.refreshSavedPage(_offset);
      if (page == null) {
        AppNotices.info(
          socket.isOnline ? AppTexts.savedFailed : AppTexts.needsConnection,
        );
        return;
      }
      _offset += page.count;
      hasMore.value = page.count > 0 && _offset < page.total;
    } finally {
      isLoadingMore.value = false;
    }
  }

  void _applyState() {
    if (isClosed) return;
    viewState.value = entries.isNotEmpty
        ? AppViewState.content
        : _hasFailed && socket.isOnline
        ? AppViewState.error
        : AppViewState.empty;
  }

  MessagePreview previewOf(SavedEntry e) => switch (e.message) {
    final m? => MessagePreview.ofMessage(m),
    null => MessagePreview.ofMark(e.mark),
  };

  ImageProvider? imageOf(SavedEntry e) {
    final tag = previewOf(e).image;
    return tag == null ? null : thumbs[tag.url];
  }

  String senderOf(SavedEntry e) {
    final sender = e.sender;
    if (sender.isEmpty) return AppTexts.previewMessage;
    final me = {(store.userId ?? '').toLowerCase(), ...store.ownNames};
    return me.contains(sender.toLowerCase())
        ? AppTexts.you
        : tickets.nameOf(sender);
  }

  /// The chat's name as the list shows it; empty when unknown.
  String chatOf(SavedEntry e) {
    final conv = e.convId;
    if (conv == 'global') return AppTexts.savedGeneral;
    if (conv == SelfConversation.id) return AppTexts.savedWorkspace;
    final row = conversations.conversations.firstWhereOrNull(
      (c) => c.convId == conv,
    );
    if (row != null) return row.title;
    final at = conv.indexOf(':');
    return at < 0 ? conv : conv.substring(at + 1);
  }

  /// The loaded rows the search box keeps: sender, chat or words.
  List<SavedEntry> get visible {
    final q = query.value.trim().toLowerCase();
    if (q.isEmpty) return entries.toList();
    return [
      for (final e in entries)
        if ('${senderOf(e)} ${chatOf(e)} ${previewOf(e).title}'
            .toLowerCase()
            .contains(q))
          e,
    ];
  }

  /// Shows the saved message in its chat.
  void show(SavedEntry e) {
    final conv = e.convId;
    final isKnown =
        conv == 'global' ||
        conv == SelfConversation.id ||
        conversations.conversations.any((c) => c.convId == conv);
    if (!isKnown) {
      AppNotices.info(AppTexts.chatNotAvailable);
      return;
    }
    final replaced = open;
    if (replaced != null) {
      replaced(conv, e.msgId);
      return;
    }
    ConversationRoute.jumpTo(conv, e.msgId);
    if (conv == SelfConversation.id) {
      if (Get.previousRoute == AppRoutes.workspace) {
        Get.back<void>();
      } else {
        Get.toNamed(AppRoutes.workspace);
      }
    } else {
      ConversationRoute.open(conv);
    }
  }

  Future<void> remove(SavedEntry e) =>
      safeCall<void>('saved', () => marks.unsave(e.msgId));
}
