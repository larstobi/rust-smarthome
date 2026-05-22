# Smart Home Backend Architecture

## Overview

The backend is built entirely on event-driven, serverless AWS services. No resources run idle — everything activates in response to device messages, user actions, or schedules.

## Components

### Device Communication
- **AWS IoT Core** — managed MQTT broker for devices (sensors, switches, thermostats, etc.) to connect to. Devices publish and subscribe to topics without any server to manage.
- **IoT Rules Engine** — routes incoming device messages to downstream services based on topic patterns and SQL-like filter rules.

### Compute
- **AWS Lambda** — all business logic runs here. Functions are triggered by IoT rules, API calls, EventBridge events, or schedules. You pay only when invoked.

### API Layer
- **API Gateway (HTTP API)** — REST endpoints for the mobile/web frontend to control devices and query state.
- **API Gateway (WebSocket API)** — real-time push updates to connected clients when device state changes.

### Data Storage
- **DynamoDB (on-demand)** — device state, user data, and device registry. On-demand capacity means zero cost when idle.
- **S3** — long-term storage for raw time-series sensor data (temperature logs, energy usage history, etc.).
- **Timestream** *(optional)* — purpose-built time-series database if you need rich querying over sensor history.

### Automation & Events
- **EventBridge** — central event bus that decouples services. A "motion detected" event can simultaneously trigger a Lambda to turn on lights, another to send a notification, and another to log the event.
- **EventBridge Scheduler** — cron-based automations, e.g. "turn off all lights at 23:00".

### Notifications
- **SNS** — push notifications and SMS alerts for security events or threshold breaches.
- **SES** — email notifications and reports.

### Authentication
- **Cognito** — user authentication for the mobile/web app. Integrates directly with API Gateway for request authorization.

## Data Flow Examples

### Device reports sensor data
```
Device → IoT Core → IoT Rule → Lambda → DynamoDB (update state)
                                       → EventBridge → Lambda → WebSocket API → App
```

### User sends a command from the app
```
App → API Gateway → Lambda → IoT Core (publish command to topic) → Device
```

### Scheduled automation
```
EventBridge Scheduler → Lambda → IoT Core (publish command) → Device
```

### Security alert
```
Device → IoT Core → IoT Rule → Lambda → SNS → Push Notification / SMS
```

## Why Serverless

- Zero idle cost — you pay only for what you use
- IoT Core handles device connections and MQTT natively at scale
- DynamoDB on-demand scales to zero between requests
- EventBridge keeps services loosely coupled, making it easy to add new automations without touching existing code
- No servers to patch, scale, or maintain
