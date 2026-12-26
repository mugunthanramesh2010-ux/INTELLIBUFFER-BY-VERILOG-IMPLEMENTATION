# IntelliBuffer Design Contract

## 1. Payload preservation

An accepted payload and its metadata must remain unchanged
while the corresponding FIFO entry is valid.

An unread entry must never be overwritten.

A storage location may be reused only after its previous
entry has been successfully consumed.

## 2. FIFO safety

- Never accept a write beyond available capacity.
- Never accept a read when no valid entry exists.
- Preserve ordering.
- Support simultaneous read/write according to the
  documented memory and handshake semantics.
- Detect illegal requests.

## 3. Reset and recovery

A normal control reset must not blindly erase the memory
array or silently discard pending data.

The design will distinguish cold initialization,
controlled reset, checkpoint recovery and unrecoverable
fault handling.

Power-loss persistence is outside the guarantee of
ordinary volatile RTL memory.

## 4. Dynamic thresholds

Warning thresholds must be calculated from runtime
measurements and bounded by actual FIFO capacity.

No fixed percentage is used as the permanent warning policy.

Full and empty conditions remain based on actual occupancy
and capacity. They are mandatory safety invariants.

## 5. Fault tolerance

The project will define and test explicit fault models:
data-bit errors, control-state corruption, pointer
inconsistency, parity/ECC errors, timeout and CDC faults.

Recovery is permitted only when state can be reconstructed
with sufficient integrity.

Unrecoverable conditions must be reported and isolated.

## 6. AI boundary

AI may recommend warning thresholds, workload policies
and configurations.

AI may not override memory protection, full/empty checks,
pointer bounds, ECC decisions or access permissions.

## 7. Generic data

The payload is a parameterized bit vector. The FIFO does
not interpret its application-level meaning.

Metadata may include byte enables, packet-end markers,
source IDs, transaction IDs, timestamps and user tags.

## 8. Verification

Every claimed feature must have directed tests,
randomized tests and relevant assertions.
