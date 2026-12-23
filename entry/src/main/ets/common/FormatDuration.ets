export function formatDuration(totalSeconds: number): string {
  if (!Number.isFinite(totalSeconds)) {
    return '--:--';
  }

  const wholeSeconds = BigInt(Math.trunc(Math.max(0, totalSeconds)));
  const hours = wholeSeconds / 3600n;
  const minutes = (wholeSeconds / 60n) % 60n;
  const seconds = (wholeSeconds % 60n).toString().padStart(2, '0');

  if (hours === 0n) {
    return `${minutes}:${seconds}`;
  }

  return `${hours}:${minutes.toString().padStart(2, '0')}:${seconds}`;
}
