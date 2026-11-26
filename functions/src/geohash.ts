const BASE32 = "0123456789bcdefghjkmnpqrstuvwxyz";

/**
 * Deterministic Base32 Geohash encoder matching the iOS `GeohashEncoder` implementation.
 * Precision 6 ≈ 1.2 km x 0.6 km cell — ideal for Bangkok neighborhood pickup queries.
 */
export function encodeGeohash(
  latitude: number,
  longitude: number,
  precision = 6
): string {
  const clampedPrecision = Math.min(Math.max(1, Math.floor(precision)), 12);
  const lat = Math.min(Math.max(latitude, -90), 90);
  const lng = Math.min(Math.max(longitude, -180), 180);

  let latMin = -90;
  let latMax = 90;
  let lngMin = -180;
  let lngMax = 180;
  let isEvenBit = true;
  let bit = 0;
  let charIndex = 0;
  let hash = "";

  while (hash.length < clampedPrecision) {
    if (isEvenBit) {
      const mid = (lngMin + lngMax) / 2;
      if (lng >= mid) {
        charIndex = (charIndex << 1) | 1;
        lngMin = mid;
      } else {
        charIndex <<= 1;
        lngMax = mid;
      }
    } else {
      const mid = (latMin + latMax) / 2;
      if (lat >= mid) {
        charIndex = (charIndex << 1) | 1;
        latMin = mid;
      } else {
        charIndex <<= 1;
        latMax = mid;
      }
    }
    isEvenBit = !isEvenBit;
    bit += 1;

    if (bit === 5) {
      hash += BASE32[charIndex];
      bit = 0;
      charIndex = 0;
    }
  }

  return hash;
}
