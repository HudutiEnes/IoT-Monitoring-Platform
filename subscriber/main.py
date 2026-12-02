import os
import json
import time
from datetime import datetime, timezone
from uuid import UUID

import paho.mqtt.client as mqtt
import psycopg


# MQTT configuration
MQTT_HOST = os.getenv("MQTT_HOST", "mqtt")
MQTT_PORT = int(os.getenv("MQTT_PORT", "1883"))
MQTT_USERNAME = os.getenv("MQTT_USERNAME")
MQTT_PASSWORD = os.getenv("MQTT_PASSWORD")

TOPIC = "sensors/#"


# Database configuration
DB_HOST = os.getenv("DB_HOST", "timescaledb")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "iot_platform")
DB_USER = os.getenv("DB_USER", "iot_user")
DB_PASSWORD = os.getenv("DB_PASSWORD")

db_connection = None


def connect_database():
    global db_connection

    while True:
        try:
            db_connection = psycopg.connect(
                host=DB_HOST,
                port=DB_PORT,
                dbname=DB_NAME,
                user=DB_USER,
                password=DB_PASSWORD
            )

            print("Connected to TimescaleDB")
            return

        except psycopg.Error as error:
            print(f"Database connection failed: {error}")
            time.sleep(5)


def get_timestamp(data):
    timestamp = data.get("timestamp")

    if timestamp is None:
        return datetime.now(timezone.utc)

    if not isinstance(timestamp, str):
        raise ValueError("timestamp must be an ISO 8601 string")

    try:
        parsed = datetime.fromisoformat(
            timestamp.replace("Z", "+00:00")
        )
    except ValueError:
        raise ValueError("Invalid ISO 8601 timestamp")

    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone.utc)

    return parsed


def validate_metadata(data):
    if not isinstance(data, dict):
        raise ValueError("Message must be a JSON object")

    device_id = data.get("device_id")
    sensor = data.get("sensor")
    position = data.get("position")
    session_id = data.get("session_id")

    if not isinstance(device_id, str) or not device_id.strip():
        raise ValueError("Missing or invalid device_id")

    if not isinstance(sensor, str) or not sensor.strip():
        raise ValueError("Missing or invalid sensor type")

    if position is not None:
        if not isinstance(position, str) or not position.strip():
            raise ValueError("Invalid position")

    if session_id is not None:
        if not isinstance(session_id, str):
            raise ValueError("session_id must be a UUID string or null")

        try:
            UUID(session_id)
        except ValueError:
            raise ValueError("Invalid session_id UUID")

    return {
        "time": get_timestamp(data),
        "device_id": device_id,
        "sensor_type": sensor,
        "position": position,
        "session_id": session_id,
        "payload": data
    }


def register_device(device_id, node_type):
    with db_connection.cursor() as cursor:
        cursor.execute(
            """
            INSERT INTO devices (device_id, node_type)
            VALUES (%s, %s)
            ON CONFLICT (device_id)
            DO UPDATE SET node_type = EXCLUDED.node_type
            """,
            (device_id, node_type)
        )


def process_message(data):
    reading = validate_metadata(data)

    # Temporary node classification based on position.
    # We can make this explicit metadata later.
    node_type = (
        "hoop" if reading["position"] == "hoop"
        else "body"
    )

    register_device(reading["device_id"], node_type)

    return reading


def on_connect(client, userdata, flags, reason_code, properties):
    if reason_code.is_failure:
        print(f"MQTT connection failed: {reason_code}")
        return

    print(f"Connected to MQTT broker: {MQTT_HOST}:{MQTT_PORT}")

    client.subscribe(TOPIC, qos=1)
    print(f"Subscribed to: {TOPIC}")


def on_message(client, userdata, message):
    global db_connection

    try:
        data = json.loads(message.payload.decode("utf-8"))

        if db_connection is None or db_connection.closed:
            connect_database()

        reading = process_message(data)

        print(
            f"Received {reading['sensor_type']} | "
            f"Device: {reading['device_id']} | "
            f"Position: {reading['position']}"
        )

        # Generic database storage will be connected here.

    except (ValueError, UnicodeDecodeError) as error:
        print(f"Invalid sensor message: {error}")

    except psycopg.Error as error:
        print(f"Database error: {error}")

        if db_connection is not None:
            db_connection.rollback()
            db_connection.close()
            db_connection = None


def main():
    connect_database()

    client = mqtt.Client(
        mqtt.CallbackAPIVersion.VERSION2,
        client_id="basketball-subscriber"
    )

    client.username_pw_set(MQTT_USERNAME, MQTT_PASSWORD)

    client.on_connect = on_connect
    client.on_message = on_message

    print("Connecting to MQTT broker...")

    client.connect(MQTT_HOST, MQTT_PORT, keepalive=60)
    client.loop_forever()


if __name__ == "__main__":
    main()

