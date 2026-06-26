# Contributing

This document defines development conventions for Trip Wallet.

## Development Principles

- Keep the app travel-focused.
- Prefer simple workflows over broad feature coverage.
- Preserve dependency boundaries.
- Put business rules in Domain.
- Put user intentions in Application use cases.
- Put persistence and platform details in Infrastructure.
- Keep SwiftUI views focused on rendering and interaction.
- Avoid massive view models.

## Coding Standards

- Use clear, domain-specific names.
- Prefer small types with explicit responsibility.
- Avoid premature abstractions.
- Keep files organized by feature or layer.
- Use decimal-safe money handling once financial logic begins.
- Add tests for calculations before UI polish.

## SwiftUI Guidelines

- Compose views from small reusable pieces.
- Keep view state local when possible.
- Move only durable, shared presentation state into observable objects.
- Do not place persistence code directly in views.
- Use the design system for shared visual language once available.

## Architecture Workflow

When adding a feature:

1. Define or update domain concepts.
2. Add use cases in Application.
3. Add infrastructure only when storage or external services are required.
4. Build the feature UI.
5. Add tests around domain rules and use cases.
6. Update documentation if the architecture, model, or roadmap changes.

## Documentation Workflow

Update docs when:

- A new product decision is made
- A model changes meaningfully
- A milestone changes scope
- A dependency rule changes
- A feature moves into or out of the MVP

## Review Checklist

- Does the change preserve dependency direction?
- Is the feature still travel-focused?
- Are calculations tested?
- Is money handled safely?
- Is UI state kept appropriately small?
- Is documentation updated where needed?
