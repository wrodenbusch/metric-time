/**
 * Temporal adapter (`Temporal.Instant`, `Temporal.ZonedDateTime`). Exact: both sides are
 * bigint nanoseconds. `Temporal` is feature-detected on `globalThis`; where it is missing,
 * pass a polyfill's `Temporal` object as the last argument. Nothing is imported.
 *
 *     import { fromTemporal, toInstant } from "earthmetrictime/temporal";
 *     fromTemporal(Temporal.Now.instant()).stamp(3);
 *     toInstant(EMT.parse("2026@346.534"));           // Temporal.Instant
 */
import { EMT } from "./emt.js";

/** Anything with exact epoch nanoseconds: `Temporal.Instant` and `Temporal.ZonedDateTime`. */
export interface EpochNanosecondsLike {
  readonly epochNanoseconds: bigint;
}

/** The part of the `Temporal` namespace this adapter uses. */
export interface TemporalLike<I = unknown> {
  Instant: { fromEpochNanoseconds(ns: bigint): I };
}

/** True if the runtime has a global `Temporal`. */
export function hasTemporal(): boolean {
  const t = (globalThis as { Temporal?: Partial<TemporalLike> }).Temporal;
  return typeof t === "object" && t !== null && typeof t.Instant?.fromEpochNanoseconds === "function";
}

function temporalOf<I>(temporal?: TemporalLike<I>): TemporalLike<I> {
  if (temporal) return temporal;
  if (!hasTemporal()) {
    throw new TypeError(
      "Temporal is not available in this runtime; pass a polyfill's Temporal as the last argument");
  }
  return (globalThis as unknown as { Temporal: TemporalLike<I> }).Temporal;
}

/** `Temporal.Instant` or `Temporal.ZonedDateTime` -> EMT, exactly. The zone is irrelevant. */
export function fromTemporal(value: EpochNanosecondsLike): EMT {
  if (value === null || typeof value !== "object" || typeof value.epochNanoseconds !== "bigint") {
    throw new TypeError(
      "fromTemporal() needs a Temporal.Instant or Temporal.ZonedDateTime " +
      "(PlainDate and PlainDateTime name no instant: attach a time zone first)");
  }
  return new EMT(value.epochNanoseconds);
}

export const fromInstant = fromTemporal;
export const fromZonedDateTime = fromTemporal;

/** EMT -> `Temporal.Instant`, exactly. Throws outside Temporal's range (±10^8 days). */
export function toInstant<I = unknown>(t: EMT, temporal?: TemporalLike<I>): I {
  return temporalOf(temporal).Instant.fromEpochNanoseconds(t.unixNs);
}

/** EMT -> `Temporal.ZonedDateTime` in `timeZone` (default UTC, the only zone EMT knows). */
export function toZonedDateTime<Z = unknown>(
  t: EMT, timeZone = "UTC", temporal?: TemporalLike<{ toZonedDateTimeISO(tz: string): Z }>,
): Z {
  return toInstant(t, temporal).toZonedDateTimeISO(timeZone);
}

/** The current instant with the runtime's full clock resolution, via `Temporal.Now`. */
export function now(temporal?: { Now: { instant(): EpochNanosecondsLike } }): EMT {
  const impl = temporal ?? (globalThis as { Temporal?: { Now: { instant(): EpochNanosecondsLike } } }).Temporal;
  if (!impl) throw new TypeError("Temporal is not available in this runtime");
  return fromTemporal(impl.Now.instant());
}
