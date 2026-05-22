# rust-smarthome

Serverless smart home backend built with Rust on AWS.

## Architecture

See [ARCHITECTURE.md](ARCHITECTURE.md) for the full design.

## Project structure

```
lambdas/
  temperature-ingest/   # Lambda: receives MQTT temperature events → Timestream
scripts/
  build-lambda.sh       # Build + zip a Lambda binary
terraform/              # All AWS infrastructure
```

## Temperature ingestion

### Data flow

```
Sensor → IoT Core (MQTT) → IoT Rule (SQL filter) → Lambda → Timestream
```

### MQTT topic

Sensors publish JSON to:

```
smarthome/sensors/<room>/temperature
```

Example payload:

```json
{
  "temperature_celsius": 21.4,
  "timestamp_ms": 1716374400000
}
```

The room name is extracted from the topic by the IoT Rule SQL query and injected
into the Lambda payload automatically — sensors don't need to repeat it in the body.

### Querying temperature history

DynamoDB Query with a `KeyConditionExpression` on the sort key. Example using the AWS CLI:

```bash
aws dynamodb query \
  --table-name smarthome-temperatures \
  --key-condition-expression "room = :r AND timestamp_ms BETWEEN :t0 AND :t1" \
  --expression-attribute-values '{
    ":r":  {"S": "living_room"},
    ":t0": {"N": "1716288000000"},
    ":t1": {"N": "1716374400000"}
  }'
```

For a graph, query the desired time range for a room and plot `timestamp_ms` vs `temperature_celsius`. To downsample for longer periods, do the bucketing in your application layer (e.g. average readings per 5-minute window).

## Building

Install the musl target (needed for Lambda's Amazon Linux 2023 runtime):

```bash
rustup target add x86_64-unknown-linux-musl
# On Debian/Ubuntu you also need the musl linker:
sudo apt install musl-tools
```

Build and package:

```bash
./scripts/build-lambda.sh temperature-ingest
```

This produces `target/lambda/temperature-ingest/bootstrap.zip`.

## Deploying

```bash
cd terraform
terraform init
terraform apply
```

The `temperature_ingest_zip` variable defaults to the path produced by the build
script. Override it if you place the zip elsewhere:

```bash
terraform apply -var="temperature_ingest_zip=/path/to/bootstrap.zip"
```
