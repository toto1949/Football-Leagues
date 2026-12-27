# Football Leagues - iOS Swift App

The Football Leagues Swift Application is a clean and scalable, reusable and maintainable iOS app built using the Model-View-ViewModel-Coordinator (MVVM-C) architecture. This project is designed to demonstrate best practices for developing iOS applications, including code organization, maintainability, and scalability.

## Features

- `View a list of football leagues.`
- `See league details, including name, country, and seasons.`
- `Surfe specific club details`
- `Navigate between views using a coordinator pattern.`
- `Fetch data from a sample API.`
- `Native Generic Reactive URLSession`
- `MVVM architecture for clean separation of concerns.`
- `Dependency injection for testability.`
- `Swift, UIKit, Xib files.`
- `Combine for reactive programming.`
- `Core data for caching`
- `SwiftLint`

## Architecture

This project follows the Model-View-ViewModel-Coordinator (MVVM-C) architecture pattern for a clean and maintainable codebase. Here's a brief overview of the components:

- **Model**: Represents the data structure of the application.
- **View**: Displays the UI and binds to ViewModels.
- **ViewModel**: Handles business logic and exposes data to the View.
- **Coordinator**: Manages navigation and flow between screens.

The project also employs Clean Architecture principles to separate concerns and promote testability.

## Getting Started

These instructions will help you set up and run the project on your local machine.

### Prerequisites

- Xcode (version 14.0 or newer)
- macOS (version 13.5 or newer)

### Installation

1. Clone the repository to your local machine.

   ```bash
   git clone https://github.com/toto1949/Football-Leagues.git
   ```

2. build and run

## App Store modernization candidate

See [Matchday](Matchday/README.md) for the new SwiftUI app and [release readiness checklist](docs/APP_STORE_READINESS.md). The original UIKit sample is retained. The new app connects to the [server-side football data gateway](backend/) rather than bundling a provider secret. Real data and live push delivery require authorized provider/APNs configuration and device verification.
