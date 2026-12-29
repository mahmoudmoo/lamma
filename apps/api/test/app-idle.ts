import { MatchService } from '../src/match/match.service';
import { PresenceService } from '../src/presence/presence.service';
import { RoomsService } from '../src/rooms/rooms.service';

import type { PrismaClient } from '../src/generated/prisma/client';
import type { INestApplication } from '@nestjs/common';
import type { Server } from 'socket.io';

/** The database counts as quiet after this long without any other connection doing anything. */
const QUIET_MS = 100;
const POLL_MS = 10;
const GIVE_UP_MS = 10_000;

/** The private state that keeps an app working after the request or event that started it. */
interface MatchInternals {
  runtimes: Map<string, { stop(): void; idle(): Promise<void> }>;
  byRoom: Map<string, string>;
  joined: Map<string, unknown>;
}
interface RoomsInternals {
  rematchTimers: Map<string, NodeJS.Timeout>;
}
interface PresenceInternals {
  server: { server: Server } | null;
  graceTimers: Map<string, NodeJS.Timeout>;
}

function internalsOf(app: INestApplication) {
  return {
    matches: app.get<unknown, MatchInternals>(MatchService),
    rooms: app.get(RoomsService),
    presence: app.get<unknown, PresenceInternals>(PresenceService),
  };
}

/**
 * Drops every server-side socket (their disconnect handlers run now, not during the next test) and
 * stops everything that would touch the database later: live matches and their bot and turn
 * timers, rematch windows and presence grace periods.
 */
async function stopBackgroundWork(app: INestApplication): Promise<void> {
  const { matches, rooms, presence } = internalsOf(app);
  for (const namespace of presence.server?.server._nsps.values() ?? []) {
    namespace.disconnectSockets(true);
  }
  const runtimes = [...matches.runtimes.values()];
  for (const runtime of runtimes) {
    runtime.stop();
  }
  await Promise.all(runtimes.map((runtime) => runtime.idle()));
  matches.runtimes.clear();
  matches.byRoom.clear();
  matches.joined.clear();
  rooms.onModuleDestroy();
  for (const timer of presence.graceTimers.values()) {
    clearTimeout(timer);
  }
  presence.graceTimers.clear();
}

function hasBackgroundWork(app: INestApplication): boolean {
  const { matches, rooms, presence } = internalsOf(app);
  return (
    matches.runtimes.size > 0 ||
    (rooms as unknown as RoomsInternals).rematchTimers.size > 0 ||
    presence.graceTimers.size > 0
  );
}

/** What any other connection is doing now, or did in the last {@link QUIET_MS}. */
function busyConnections(prisma: PrismaClient): Promise<{ state: string; query: string }[]> {
  return prisma.$queryRaw<{ state: string; query: string }[]>`
    SELECT state, left(query, 120) AS query FROM pg_stat_activity
    WHERE datname = current_database() AND pid <> pg_backend_pid()
      AND backend_type = 'client backend'
      AND (state <> 'idle'
        OR state_change > clock_timestamp() - make_interval(secs => ${QUIET_MS / 1000}::float8))`;
}

/**
 * Waits until the app has finished what earlier tests set in motion, so that emptying the tables
 * neither deadlocks with it (Postgres `40P01`) nor lets its late writes land in the next test.
 *
 * Work nothing awaits (`void this.matches.start(…)`, a disconnect handler) is only visible at the
 * database: it is over once no connection has done anything for {@link QUIET_MS}, far longer than
 * the gap between two statements of one chain. Until then the background work is stopped again on
 * every look, since work still in flight may start more (a match that had only just been created).
 */
export async function appIdle(app: INestApplication, prisma: PrismaClient): Promise<void> {
  const giveUpAt = Date.now() + GIVE_UP_MS;
  for (;;) {
    await stopBackgroundWork(app);
    const busy = await busyConnections(prisma);
    if (busy.length === 0 && !hasBackgroundWork(app)) {
      return;
    }
    if (Date.now() > giveUpAt) {
      throw new Error(`The app never stopped using the database: ${JSON.stringify(busy)}`);
    }
    await new Promise((resolve) => setTimeout(resolve, POLL_MS));
  }
}
