# Tropical Cyclone Wind Index

## Overview

The Tropical Cyclone Wind Index is a parametric insurance smart contract system designed to provide wind damage coverage using best-track and reanalysis swaths. This decentralized solution enables automated payouts based on verified tropical cyclone wind intensity data, eliminating traditional claim processing delays.

## System Architecture

This project consists of three interconnected smart contracts that work together to provide comprehensive parametric wind damage coverage:

### 1. Track Intensity Oracle
- Ingests and stores JTWC (Joint Typhoon Warning Center) and NHC (National Hurricane Center) best track data
- Records radius of gale-force winds (34+ knots)
- Records radius of hurricane-force winds (64+ knots)
- Provides verified cyclone position and intensity information
- Maintains historical storm track records

### 2. Windfield Reconstruction
- Implements Holland parametric wind model
- Generates surface wind gust swaths from track data
- Calculates maximum sustained winds at specific locations
- Creates spatial wind intensity distributions
- Processes reanalysis data for accurate wind field modeling

### 3. Wind Trigger Payouts
- Defines payout tiers based on wind thresholds
- Evaluates 1-minute sustained wind speeds
- Evaluates peak gust measurements
- Automatically triggers payments when thresholds are exceeded
- Manages policy parameters and beneficiary information

## Use Cases

### Parametric Insurance
- Automatic payouts triggered by verified wind speeds
- No need for manual damage assessment
- Transparent and tamper-proof claim processing

### Risk Management
- Real-time wind exposure monitoring
- Historical storm data analysis
- Portfolio risk assessment

### Disaster Response
- Rapid fund deployment after cyclone events
- Automated emergency relief distribution
- Transparent tracking of disaster aid

## Key Features

- **Decentralized Data**: All cyclone tracking and wind measurements stored on-chain
- **Automated Execution**: Smart contracts automatically trigger payouts based on verified data
- **Transparent Rules**: Payout tiers and trigger conditions are publicly visible
- **Immutable Records**: Historical storm data preserved permanently
- **No Intermediaries**: Direct peer-to-peer parametric insurance without traditional insurers

## Technical Specifications

### Data Sources
- JTWC Best Track Database
- NHC Atlantic/Pacific Hurricane Database (HURDAT2)
- ERA5 Reanalysis Data
- Real-time tropical cyclone advisories

### Wind Models
- Holland parametric wind profile
- Rankine vortex approximation
- Surface roughness adjustments
- Boundary layer wind reduction

### Payout Structure
- **Tier 1**: Tropical storm force (34-63 knots sustained)
- **Tier 2**: Category 1-2 hurricane force (64-95 knots sustained)
- **Tier 3**: Major hurricane force (96+ knots sustained)
- **Gust Multiplier**: Additional payouts for peak gusts exceeding thresholds

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity smart contract development tool
- [Node.js](https://nodejs.org/) - JavaScript runtime for testing
- Stacks wallet for deployment

### Installation

```bash
# Clone the repository
git clone https://github.com/htftffgyg-spec/Tropical-Cyclone-Wind-Index.git

# Navigate to project directory
cd Tropical-Cyclone-Wind-Index

# Install dependencies
npm install
```

### Development

```bash
# Check contract syntax
clarinet check

# Run tests
clarinet test

# Open Clarinet console
clarinet console
```

## Contract Interaction

### Submitting Track Data
```clarity
(contract-call? .track-intensity-oracle submit-track-point
  storm-id
  latitude
  longitude
  max-sustained-wind
  gale-radius
  hurricane-radius
  timestamp
)
```

### Generating Wind Field
```clarity
(contract-call? .windfield-reconstruction calculate-wind-at-location
  storm-id
  target-latitude
  target-longitude
  timestamp
)
```

### Evaluating Payouts
```clarity
(contract-call? .wind-trigger-payouts evaluate-policy
  policy-id
  location-latitude
  location-longitude
  wind-speed
  gust-speed
)
```

## Testing

The project includes comprehensive unit tests for each contract:

```bash
# Run all tests
npm test

# Run specific contract tests
clarinet test tests/track-intensity-oracle_test.ts
clarinet test tests/windfield-reconstruction_test.ts
clarinet test tests/wind-trigger-payouts_test.ts
```

## Security Considerations

- Oracle data should be verified from multiple trusted sources
- Wind calculations use established meteorological models
- Payout triggers require consensus validation
- Contract ownership controls critical functions
- Emergency pause functionality for anomalous conditions

## Roadmap

- [ ] Integration with additional weather data sources
- [ ] Multi-signature oracle validation
- [ ] Advanced wind field models (e.g., GFDL, WRF)
- [ ] Climate index integration (ENSO, MJO)
- [ ] Mobile application for policy management
- [ ] Cross-chain compatibility

## Contributing

Contributions are welcome! Please follow these guidelines:

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request with detailed description

## License

MIT License - see LICENSE file for details

## Acknowledgments

- Joint Typhoon Warning Center (JTWC)
- National Hurricane Center (NHC)
- ECMWF for ERA5 reanalysis data
- Holland (1980) parametric wind model
- Stacks blockchain community

## Contact

For questions, suggestions, or collaborations:
- GitHub Issues: [Project Issues](https://github.com/htftffgyg-spec/Tropical-Cyclone-Wind-Index/issues)
- Repository: [Tropical-Cyclone-Wind-Index](https://github.com/htftffgyg-spec/Tropical-Cyclone-Wind-Index)

## Disclaimer

This system provides parametric insurance tools based on meteorological data. Users should conduct their own risk assessment and understand that payouts are triggered solely by wind speed thresholds, not actual damage. Past performance of cyclone models does not guarantee future accuracy.
