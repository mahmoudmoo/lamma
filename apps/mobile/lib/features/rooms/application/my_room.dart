import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

/// The open room the player sits in (Dec 31): a match still being played, or a lobby, to go back
/// to. Null when there is none, or when it could not be read. Home reads it again each time it
/// shows.
final FutureProvider<MyRoom?> myRoomProvider = FutureProvider<MyRoom?>((ref) async {
  try {
    return await ref.read(roomsApiProvider).mine();
  } on Object {
    return null;
  }
});
