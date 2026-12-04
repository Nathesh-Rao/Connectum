import 'scenes/chat_approvals_scene.dart';
import 'scenes/chat_composer_scenes.dart';
import 'scenes/chat_direct_scene.dart';
import 'scenes/chat_encrypted_scene.dart';
import 'scenes/chat_group_scene.dart';
import 'scenes/chat_list_scene.dart';
import 'scenes/chat_selection_scene.dart';
import 'scenes/message_action_scenes.dart';
import 'scenes/chat_states_scene.dart';
import 'scenes/connection_scenes.dart';
import 'scenes/form_scenes.dart';
import 'scenes/forms_sheet_scene.dart';
import 'scenes/form_read_only_scene.dart';
import 'scenes/inbox_scenes.dart';
import 'scenes/location_scenes.dart';
import 'scenes/notifications_scenes.dart';
import 'scenes/ocr_scenes.dart';
import '../../features/conversation/voice/voice_recorder.dart';
import 'scenes/smart_view_scenes.dart';
import 'scenes/voice_scenes.dart';
import 'studio_scene.dart';

/// Every scene of the studio, in the order of the gallery and "Next scene".
class StudioRegistry {
  StudioRegistry._();

  static final scenes = <StudioScene>[
    StudioScene(
      id: 'chat_group',
      title: 'Group chat: every message kind',
      group: 'Chat',
      builder: (_) => const ChatGroupScene(),
    ),
    StudioScene(
      id: 'chat_list_swipe',
      title: 'Chat list: a row swiped open',
      group: 'Chat',
      builder: (_) => const ChatListScene(),
    ),
    StudioScene(
      id: 'chat_approvals',
      title: 'Approval flow and records',
      group: 'Chat',
      builder: (_) => const ChatApprovalsScene(),
    ),
    StudioScene(
      id: 'connection_request_workspace',
      title: 'Connection requests in My Work Space',
      group: 'Chat',
      builder: (_) => const ConnectionRequestWorkspaceScene(),
    ),
    StudioScene(
      id: 'connection_request_chat',
      title: 'A connection request in a chat',
      group: 'Chat',
      builder: (_) => const ConnectionRequestChatScene(),
    ),
    StudioScene(
      id: 'chat_list_with_requests',
      title: 'Chat list with a request and new connections',
      group: 'Chat',
      builder: (_) => const ChatListWithRequestsScene(),
    ),
    StudioScene(
      id: 'chat_direct',
      title: 'Direct chat, end-to-end',
      group: 'Chat',
      builder: (_) => const ChatDirectScene(),
    ),
    StudioScene(
      id: 'chat_composer_tray',
      title: 'Composer: staged attachments',
      group: 'Chat',
      builder: (_) => const ChatComposerScene(mode: ComposerMode.tray),
    ),
    StudioScene(
      id: 'chat_composer_reply',
      title: 'Composer: replying',
      group: 'Chat',
      builder: (_) => const ChatComposerScene(mode: ComposerMode.reply),
    ),
    StudioScene(
      id: 'chat_composer_edit',
      title: 'Composer: editing',
      group: 'Chat',
      builder: (_) => const ChatComposerScene(mode: ComposerMode.edit),
    ),
    StudioScene(
      id: 'chat_composer_emoji_panel',
      title: 'Composer: emoji panel open',
      group: 'Chat',
      builder: (_) => const ChatComposerScene(mode: ComposerMode.emojiPanel),
    ),
    StudioScene(
      id: 'chat_composer_emoji_suggestion',
      title: 'Composer: emoji suggestion',
      group: 'Chat',
      builder: (_) =>
          const ChatComposerScene(mode: ComposerMode.emojiSuggestion),
    ),
    StudioScene(
      id: 'voice_recording',
      title: 'Voice message: recording',
      group: 'Chat',
      builder: (_) => const VoiceRecordingScene(phase: VoiceRecPhase.holding),
    ),
    StudioScene(
      id: 'voice_locked',
      title: 'Voice message: locked recording',
      group: 'Chat',
      builder: (_) => const VoiceRecordingScene(phase: VoiceRecPhase.locked),
    ),
    StudioScene(
      id: 'voice_preview',
      title: 'Voice message: preview before sending',
      group: 'Chat',
      builder: (_) => const VoiceRecordingScene(phase: VoiceRecPhase.preview),
    ),
    StudioScene(
      id: 'voice_bubbles',
      title: 'Voice messages: sent, received, playing, group',
      group: 'Chat',
      builder: (_) => const VoiceBubblesScene(),
    ),
    StudioScene(
      id: 'message_menu_text',
      title: 'Message actions: a text message',
      group: 'Chat',
      builder: (_) => const MessageActionScene(MessageActionKind.text),
    ),
    StudioScene(
      id: 'message_menu_media',
      title: 'Message actions: a photo',
      group: 'Chat',
      builder: (_) => const MessageActionScene(MessageActionKind.media),
    ),
    StudioScene(
      id: 'message_menu_group_admin',
      title: 'Message actions: their message in a group',
      group: 'Chat',
      builder: (_) => const MessageActionScene(MessageActionKind.group),
    ),
    StudioScene(
      id: 'message_multi_select',
      title: 'Message actions: several selected',
      group: 'Chat',
      builder: (_) => const MessageActionScene(MessageActionKind.many),
    ),
    StudioScene(
      id: 'pinned_bar_variants',
      title: 'Pinned bar: one per kind of message',
      group: 'Chat',
      builder: (_) => const PinnedVariantsScene(),
    ),
    StudioScene(
      id: 'pinned_list',
      title: 'Pinned messages list',
      group: 'Chat',
      builder: (_) => const PinnedListScene(),
    ),
    StudioScene(
      id: 'saved_list',
      title: 'Saved messages list',
      group: 'Chat',
      builder: (_) => const SavedListScene(),
    ),
    StudioScene(
      id: 'chat_selection',
      title: 'Selection and reactions',
      group: 'Chat',
      builder: (_) => const ChatSelectionScene(),
    ),
    StudioScene(
      id: 'chat_states',
      title: 'Message states and rows',
      group: 'Chat',
      builder: (_) => const ChatStatesScene(),
    ),
    StudioScene(
      id: 'chat_encrypted',
      title: 'Encrypted chat: notice and waiting messages',
      group: 'Chat',
      builder: (_) => const ChatEncryptedScene(),
    ),
    StudioScene(
      id: 'notifications_all',
      title: 'Notifications: every kind',
      group: 'Notifications',
      builder: (_) => const NotificationsScene(mode: NotificationsMode.all),
    ),
    StudioScene(
      id: 'notifications_actions',
      title: 'Notifications: menu and mark all read',
      group: 'Notifications',
      builder: (_) => const NotificationsScene(mode: NotificationsMode.actions),
    ),
    StudioScene(
      id: 'notifications_swipe',
      title: 'Notifications: swipe to dismiss',
      group: 'Notifications',
      builder: (_) => const NotificationsScene(mode: NotificationsMode.swipe),
    ),
    StudioScene(
      id: 'notifications_empty',
      title: 'Notifications: empty',
      group: 'Notifications',
      builder: (_) => const NotificationsScene(mode: NotificationsMode.empty),
    ),
    StudioScene(
      id: 'notifications_off',
      title: 'Notifications: turned off on the phone',
      group: 'Notifications',
      builder: (_) =>
          const NotificationsScene(mode: NotificationsMode.permissionRow),
    ),
    StudioScene(
      id: 'notifications_permission',
      title: 'Notifications: permission prompt',
      group: 'Notifications',
      builder: (_) =>
          const NotificationsScene(mode: NotificationsMode.permission),
    ),
    StudioScene(
      id: 'inbox_records_me',
      title: 'Records: Me',
      group: 'Inbox',
      builder: (_) => const InboxScene(mode: InboxMode.recordsMe),
    ),
    StudioScene(
      id: 'inbox_records_team',
      title: 'Records: My Team',
      group: 'Inbox',
      builder: (_) => const InboxScene(mode: InboxMode.recordsTeam),
    ),
    StudioScene(
      id: 'inbox_records_search',
      title: 'Records: search',
      group: 'Inbox',
      builder: (_) => const InboxScene(mode: InboxMode.search),
    ),
    StudioScene(
      id: 'inbox_approvals',
      title: 'Approvals',
      group: 'Inbox',
      builder: (_) => const InboxScene(mode: InboxMode.approvals),
    ),
    StudioScene(
      id: 'inbox_approvals_expanded',
      title: 'Approvals: card opened (pills)',
      group: 'Inbox',
      builder: (_) => const InboxScene(mode: InboxMode.approvalsExpanded),
    ),
    StudioScene(
      id: 'inbox_filter_popup',
      title: 'Approvals: filter popup',
      group: 'Inbox',
      builder: (_) => const InboxScene(mode: InboxMode.approvalsFilter),
    ),
    StudioScene(
      id: 'inbox_empty',
      title: 'Inbox: empty',
      group: 'Inbox',
      builder: (_) => const InboxScene(mode: InboxMode.empty),
    ),
    StudioScene(
      id: 'inbox_dense',
      title: 'Inbox: many records',
      group: 'Inbox',
      builder: (_) => const InboxScene(mode: InboxMode.dense),
    ),
    StudioScene(
      id: 'smartview_overview',
      title: 'Cards: Purchase requests',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.overview),
    ),
    StudioScene(
      id: 'smartview_table',
      title: 'Table view',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.table),
    ),
    StudioScene(
      id: 'smartview_drawer',
      title: 'Drawer: structures',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.drawer),
    ),
    StudioScene(
      id: 'smartview_search',
      title: 'Search',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.search),
    ),
    StudioScene(
      id: 'smartview_views',
      title: 'Saved view, grouped',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.views),
    ),
    StudioScene(
      id: 'smartview_fab',
      title: 'Speed dial',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.fab),
    ),
    StudioScene(
      id: 'smartview_kpi',
      title: 'KPI sheet',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.kpi),
    ),
    StudioScene(
      id: 'smartview_charts',
      title: 'Charts sheet',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.charts),
    ),
    StudioScene(
      id: 'smartview_record',
      title: 'Record sheet',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.record),
    ),
    StudioScene(
      id: 'smartview_xlsx',
      title: 'Spreadsheet preview (xlsx)',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.fileXlsx),
    ),
    StudioScene(
      id: 'smartview_pdf',
      title: 'PDF preview',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.filePdf),
    ),
    StudioScene(
      id: 'smartview_image',
      title: 'Image preview',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.fileImage),
    ),
    StudioScene(
      id: 'smartview_docx',
      title: 'Word preview',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.fileDocx),
    ),
    StudioScene(
      id: 'smartview_pptx',
      title: 'Slides preview',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.filePptx),
    ),
    StudioScene(
      id: 'smartview_zip',
      title: 'Zip listing',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.fileZip),
    ),
    StudioScene(
      id: 'smartview_text',
      title: 'Text preview',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.fileText),
    ),
    StudioScene(
      id: 'smartview_csv',
      title: 'CSV preview',
      group: 'Smart View',
      builder: (_) => const SmartViewScene(mode: SmartViewMode.fileCsv),
    ),
    StudioScene(
      id: 'forms_sheet',
      title: 'Forms sheet',
      group: 'Forms',
      builder: (_) => const FormsSheetScene(),
    ),
    StudioScene(
      id: 'forms_sheet_search',
      title: 'Forms sheet: searching',
      group: 'Forms',
      builder: (_) => const FormsSheetScene(query: 're'),
    ),
    StudioScene(
      id: 'form_all_fields',
      title: 'Form: every field type',
      group: 'Forms',
      builder: (_) => const AllFieldsFormScene(),
    ),
    StudioScene(
      id: 'form_read_only',
      title: 'Form: read-only fields',
      group: 'Forms',
      builder: (_) => const ReadOnlyFieldsScene(),
    ),
    StudioScene(
      id: 'form_location',
      title: 'Location field: empty, filled, read only',
      group: 'Forms',
      builder: (_) => const LocationFieldScene(),
    ),
    StudioScene(
      id: 'form_location_picker',
      title: 'Location: pick on map',
      group: 'Forms',
      builder: (_) => const LocationPickerScene(),
    ),
    StudioScene(
      id: 'ocr_entry_card',
      title: 'Fill from a document: the card',
      group: 'Forms',
      builder: (_) => const OcrEntryScene(),
    ),
    StudioScene(
      id: 'ocr_reading',
      title: 'Fill from a document: reading',
      group: 'Forms',
      builder: (_) => const OcrReadingScene(),
    ),
    StudioScene(
      id: 'ocr_review_automatic',
      title: 'From your document: matched',
      group: 'Forms',
      builder: (_) => const OcrReviewScene(),
    ),
    StudioScene(
      id: 'ocr_review_remembered',
      title: 'From your document: remembered',
      group: 'Forms',
      builder: (_) => const OcrReviewScene(isRemembered: true),
    ),
    StudioScene(
      id: 'ocr_review_nothing_matched',
      title: 'From your document: nothing matched',
      group: 'Forms',
      builder: (_) => const OcrReviewScene(isUnmatched: true),
    ),
  ];

  static StudioScene? byId(String? id) {
    for (final s in scenes) {
      if (s.id == id) return s;
    }
    return null;
  }
}
