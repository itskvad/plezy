import '../media/media_hub.dart';

String browseHubKey(MediaHub hub) => '${hub.serverId ?? ''}:${hub.id}';

/// Compare the parts of hub state used to reconcile rail focus.
bool browseHubStateChanged(List<MediaHub> oldHubs, List<MediaHub> newHubs, int index) {
  if (index < 0 || index >= oldHubs.length || index >= newHubs.length) return true;
  final oldHub = oldHubs[index];
  final newHub = newHubs[index];
  if (browseHubKey(oldHub) != browseHubKey(newHub) ||
      oldHub.more != newHub.more ||
      oldHub.items.length != newHub.items.length) {
    return true;
  }
  // Copy-on-write refreshes share unchanged item lists. Comparing their keys
  // would construct a global key for every item on both sides.
  if (identical(oldHub.items, newHub.items)) return false;
  for (var j = 0; j < oldHub.items.length; j++) {
    if (oldHub.items[j].globalKey != newHub.items[j].globalKey) return true;
  }
  return false;
}

bool sameBrowseHubsState(List<MediaHub> oldHubs, List<MediaHub> newHubs) {
  if (identical(oldHubs, newHubs)) return true;
  if (oldHubs.length != newHubs.length) return false;
  for (var i = 0; i < oldHubs.length; i++) {
    if (browseHubStateChanged(oldHubs, newHubs, i)) return false;
  }
  return true;
}
