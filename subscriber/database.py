import os
import time

import psycopg
from psycopg.types.json import Jsonb


# Database configuration
DB_HOST = os.getenv("DB_HOST", "timescaledb")
DB_PORT = int(os.getenv("DB_PORT", "5432"))
DB_NAME = os.getenv("DB_NAME", "iot_platform")
DB_USER = os.getenv("DB_USER", "iot_user")
DB_PASSWORD = os.getenv("DB_PASSWORD")


def connect_database():
    while True:
        try:
            connection = psycopg.connect(
                host=DB_HOST,
                port=DB_PORT,
                dbname=DB_NAME,
                user=DB_USER,
                password=DB_PASSWORD
            )

            print("Connected to TimescaleDB")
            return connection

        except psycopg.Error as error:
            print(f"Database connection failed: {error}")
            time.sleep(5)


def register_device(connection, device_id, node_type):
    with connection.cursor() as cursor:
        cursor.execute(
            """
            INSERT INTO devices (device_id, node_type)
            VALUES (%s, %s)
            ON CONFLICT (device_id)
            DO UPDATE SET node_type = EXCLUDED.node_type
            """,
            (device_id, node_type)
        )


def insert_raw_reading(connection, reading):
    with connection.cursor() as cursor:
        cursor.execute(
            """
            INSERT INTO raw_sensor_readings (
                time,
                session_id,
                device_id,
                sensor_type,
                position,
                payload
            )
            VALUES (%s, %s, %s, %s, %s, %s)
            """,
            (
                reading["time"],
                reading["session_id"],
                reading["device_id"],
                reading["sensor_type"],
                reading["position"],
                Jsonb(reading["payload"])
            )
        )


def store_reading(connection, reading, node_type):
    try:
        register_device(
            connection,
            reading["device_id"],
            node_type
        )

        insert_raw_reading(connection, reading)

        connection.commit()

    except psycopg.Error:
        connection.rollback()
        raise
