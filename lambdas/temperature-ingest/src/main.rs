use anyhow::Context;
use aws_sdk_dynamodb::{types::AttributeValue, Client};
use lambda_runtime::{run, service_fn, Error, LambdaEvent};
use serde::{Deserialize, Serialize};
use tracing::info;

/// The JSON payload published by a temperature sensor over MQTT.
///
/// Sensors publish to the topic:  smarthome/sensors/<room>/temperature
/// The IoT Rule SQL query injects the room from the topic, so the sensor
/// only needs to send the measurement itself:
///
/// ```json
/// { "temperature_celsius": 21.4, "timestamp_ms": 1716374400000 }
/// ```
///
/// The `room` field is added automatically by the IoT Rule:
///   SELECT *, topic(3) AS room FROM 'smarthome/sensors/+/temperature'
#[derive(Debug, Deserialize)]
struct TemperatureEvent {
    /// Room identifier injected by the IoT Rule, e.g. "living_room".
    room: String,

    /// Temperature reading in degrees Celsius.
    temperature_celsius: f64,

    /// Unix timestamp in milliseconds from the sensor clock.
    /// Falls back to Lambda ingestion time when absent.
    timestamp_ms: Option<i64>,
}

/// Response returned to the IoT Rule engine (informational only).
#[derive(Debug, Serialize)]
struct IngestResponse {
    status: String,
    room: String,
}

#[tokio::main]
async fn main() -> Result<(), Error> {
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("info")),
        )
        .json()
        .init();

    let config = aws_config::load_from_env().await;
    let client = Client::new(&config);

    run(service_fn(|event: LambdaEvent<TemperatureEvent>| {
        handle(event, &client)
    }))
    .await
}

async fn handle(
    event: LambdaEvent<TemperatureEvent>,
    client: &Client,
) -> Result<IngestResponse, Error> {
    let payload = event.payload;

    info!(
        room = %payload.room,
        temperature = payload.temperature_celsius,
        "Received temperature event"
    );

    write_to_dynamodb(client, &payload)
        .await
        .context("Failed to write temperature record to DynamoDB")?;

    Ok(IngestResponse {
        status: "ok".to_string(),
        room: payload.room,
    })
}

/// Writes a single temperature reading to DynamoDB.
///
/// Table schema
/// ────────────
///   Table name    : smarthome-temperatures   (DYNAMODB_TABLE env var)
///   Partition key : room         (String) — e.g. "living_room"
///   Sort key      : timestamp_ms (Number) — Unix milliseconds
///   Attribute     : temperature_celsius (Number)
///   Attribute     : expires_at   (Number) — Unix seconds, used for TTL
///
/// Querying for a graph
/// ────────────────────
/// To fetch all readings for a room in a time window, use a Query with:
///   KeyConditionExpression: "room = :r AND timestamp_ms BETWEEN :t0 AND :t1"
///
/// DynamoDB sorts items by sort key within a partition, so this is an
/// efficient range scan — no full-table scan needed.
async fn write_to_dynamodb(client: &Client, event: &TemperatureEvent) -> anyhow::Result<()> {
    let table_name =
        std::env::var("DYNAMODB_TABLE").unwrap_or_else(|_| "smarthome-temperatures".to_string());

    let retention_days: u64 = std::env::var("RETENTION_DAYS")
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(365);

    let now_ms = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .expect("system clock is before epoch")
        .as_millis() as i64;

    let timestamp_ms = event.timestamp_ms.unwrap_or(now_ms);

    // TTL: current time + retention window, in seconds
    let expires_at = (now_ms / 1000) + (retention_days as i64 * 86_400);

    client
        .put_item()
        .table_name(&table_name)
        // Primary key
        .item("room", AttributeValue::S(event.room.clone()))
        .item("timestamp_ms", AttributeValue::N(timestamp_ms.to_string()))
        // Data
        .item(
            "temperature_celsius",
            AttributeValue::N(event.temperature_celsius.to_string()),
        )
        // TTL — DynamoDB will automatically delete the item after this time
        .item("expires_at", AttributeValue::N(expires_at.to_string()))
        .send()
        .await
        .context("DynamoDB PutItem failed")?;

    info!(
        room = %event.room,
        temperature = event.temperature_celsius,
        timestamp_ms,
        expires_at,
        "Successfully wrote temperature record to DynamoDB"
    );

    Ok(())
}
