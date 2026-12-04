/// The `/sd` action names the app sends that have no feature constants file of
/// their own (records and tasks: `RecordCmd` / `TaskCmd`, saved and pinned
/// messages: `MarkCmd`, Smart View: `SvCmd`). Every name sent is listed in
/// `docs/api-events-and-endpoints.md`
/// (`test/core/api_reference_doc_test.dart`).
abstract final class WsActions {
  // Forms and their choices
  static const tstructGet = 'tstruct.get';
  static const tstructUserGet = 'tstruct.user.get';
  static const optionsList = 'options.list';
  static const optionsCategories = 'options.categories';
  static const optionRun = 'option.run';
  static const linkOpen = 'link.open';
  static const formOptions = 'form.options';
  static const formInherit = 'form.inherit';
  static const isourceValues = 'isource.values';
  static const cfgLookups = 'cfg.lookups';
  static const availSlots = 'avail.slots';
  static const globalsList = 'globals.list';
  static const globalsResolve = 'globals.resolve';

  // People, connections, requests and profile
  static const usersColleagues = 'users.colleagues';
  static const usersSearch = 'users.search';
  static const assocList = 'assoc.list';
  static const assocInvite = 'assoc.invite';
  static const assocRemove = 'assoc.remove';
  static const reqList = 'req.list';
  static const reqTeam = 'req.team';
  static const reqRespond = 'req.respond';
  static const connectLookup = 'connect.lookup';
  static const connectScan = 'connect.scan';
  static const connectMy = 'connect.my';
  static const connectRotate = 'connect.rotate';
  static const profileGet = 'profile.get';
  static const profileUpdate = 'profile.update';

  // `#` commands and permissions
  static const cmdList = 'cmd.list';
  static const permMine = 'perm.mine';

  // Conversations
  static const convList = 'conv.list';
  static const convPin = 'conv.pin';
  static const convUnpin = 'conv.unpin';
  static const convMute = 'conv.mute';
  static const convUnmute = 'conv.unmute';
  static const convRead = 'conv.read';
  static const convDelivered = 'conv.delivered';
  static const convReaders = 'conv.readers';
  static const convUnread = 'conv.unread';
  static const recordNames = 'record.names';
  static const recordRename = 'record.rename';
  static const orgName = 'org.name';
  static const careNames = 'care.names';

  // Notification feed
  static const feedSummary = 'feed.summary';
  static const feedList = 'feed.list';
  static const feedRead = 'feed.read';
  static const feedResolve = 'feed.resolve';
  static const feedDismiss = 'feed.dismiss';
  static const feedClear = 'feed.clear';

  // End-to-end encryption
  static const e2eStatus = 'e2e.status';
  static const e2eRegister = 'e2e.register';
  static const e2eRemove = 'e2e.remove';
  static const e2eDevices = 'e2e.devices';
  static const e2eGroupDevices = 'e2e.group_devices';
  static const e2eSyncPending = 'e2e.sync.pending';
  static const e2eSyncPage = 'e2e.sync.page';
  static const e2eSyncPut = 'e2e.sync.put';
  static const e2eSyncDone = 'e2e.sync.done';
  static const e2eSyncApproved = 'e2e.sync.approved';

  // Smart View saved views
  static const smartViews = 'smartview.views';
  static const smartViewsSave = 'smartview.views.save';

  // AI
  static const aiAgents = 'ai.agents';
  static const assistantRelay = 'assistant.relay';
  static const careSummary = 'care.summary';
  static const careThread = 'care.thread';
}

/// The first word of every other line the app puts on the socket: the chat
/// protocol's text commands, `/sd` itself and the one `#` line the app builds.
abstract final class WsCommands {
  static const sd = '/sd';
  static const cid = '/c';
  static const quit = '/quit';

  static const msg = '/msg';
  static const groupMsg = '/groupmsg';
  static const hostMsg = '/hostmsg';
  static const self = '/self';
  static const reply = '/reply';
  static const replyDm = '/replydm';
  static const replyGroup = '/replygroup';
  static const replySelf = '/replyself';
  static const edit = '/edit';
  static const delete = '/delete';
  static const react = '/react';
  static const typing = '/typing';
  static const history = '/history';

  static const list = '/list';
  static const conversations = '/conversations';
  static const groups = '/groups';
  static const hosts = '/hosts';
  static const createGroup = '/creategroup';
  static const addMember = '/addmember';

  static const setAvatar = '/setavatar';
  static const removeAvatar = '/removeavatar';
  static const setStatus = '/setstatus';
  static const setPresence = '/setpresence';

  static const cmds = '/cmds';
  static const cmdComplete = '/cmdcomplete';
  static const hashHelp = '#help';
}

/// The `event` names of `sd_event` frames the connection and thread code
/// listens for (received, never sent).
abstract final class SdEvents {
  static const frame = 'sd_event';
  static const requestCreated = 'request_created';
  static const requestResolved = 'request_resolved';
  static const associationsChanged = 'associations_changed';
  static const membershipAdded = 'membership_added';
}

/// The `type` of received chat frames named outside the message code.
abstract final class WsEvents {
  static const groupSystem = 'group_system';
  static const addedToGroup = 'added_to_group';
  static const linkPreview = 'link_preview';
  static const dmLinkPreview = 'dm_link_preview';
  static const groupLinkPreview = 'group_link_preview';

  /// `{id, change, conversation}`: one of my devices changed a chat's state.
  static const conversationChanged = 'conversation_changed';
}
