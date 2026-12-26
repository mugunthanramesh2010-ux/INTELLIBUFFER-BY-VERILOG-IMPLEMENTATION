# AI Implementation Policy

## RTL algorithms

- EWMA
- CUSUM
- Bounded dynamic threshold calculation
- Hardware workload indicators
- Predictive warning interface

## Python models

- Linear regression
- Kalman filtering
- Isolation Forest
- Random Forest
- Gradient Boosting
- ARIMA
- LSTM
- Temporal Convolutional Network
- K-means
- Change-point detection
- Bayesian optimization
- Reinforcement learning

## Integration

Telemetry is collected from simulation or Cocotb.
Python generates recommendations and model results.
Only validated, bounded configuration values may be
sent to the RTL configuration interface.

Complex ML training remains in Python. Selected trained
models may later be exported for fixed-point RTL inference.

AI never replaces deterministic hardware protection.
