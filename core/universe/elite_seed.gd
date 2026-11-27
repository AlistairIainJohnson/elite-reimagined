class_name EliteSeed

## Pure, deterministic 6502 Tribonacci seed stepper and Galactic Hyperdrive rotator.
## Replicates TT20 and Ghy routines from BBC Micro Elite (1984).

## Executes a single Tribonacci twist on three 16-bit unsigned integers:
## s0' = s1, s1' = s2, s2' = (s0 + s1 + s2) mod 65536
static func twist_once(seeds: PackedInt32Array) -> PackedInt32Array:
	var s0: int = seeds[0] & 0xFFFF
	var s1: int = seeds[1] & 0xFFFF
	var s2: int = seeds[2] & 0xFFFF
	var next_s2: int = (s0 + s1 + s2) & 0xFFFF
	return PackedInt32Array([s1, s2, next_s2])

## Advances the PRNG from one star system to the next by twisting 4 times (TT20).
static func twist_system(seeds: PackedInt32Array) -> PackedInt32Array:
	var current: PackedInt32Array = seeds.duplicate()
	for i in range(4):
		current = twist_once(current)
	return current

## Rotates an 8-bit byte 1 bit to the left: ((b << 1) & 0xFF) | (b >> 7).
static func rotate_byte_left(b: int) -> int:
	b &= 0xFF
	return ((b << 1) & 0xFF) | (b >> 7)

## Performs Galactic Hyperdrive seed rotation (Ghy):
## Rotates each of the 6 seed bytes left by 1 bit within its byte.
## Exactly 8 galactic jumps return the seed state to Galaxy 0.
static func galactic_hyperdrive(seeds: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array([0, 0, 0])
	for i in range(3):
		var lo: int = rotate_byte_left(seeds[i] & 0xFF)
		var hi: int = rotate_byte_left((seeds[i] >> 8) & 0xFF)
		out[i] = lo | (hi << 8)
	return out
