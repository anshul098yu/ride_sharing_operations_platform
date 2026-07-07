import os
from azure.storage.blob import BlobServiceClient

print("Starting ingestion of multiple files...")

connection_string = os.getenv("ADLS_CONNECTION_STRING")
container = os.getenv("ADLS_CONTAINER")

if not connection_string or not container:
    print("Missing environment variables")
    exit(1)

blob_service_client = BlobServiceClient.from_connection_string(connection_string)
container_client = blob_service_client.get_container_client(container)

# List of files to upload
files = ["trips.csv", "drivers.csv", "pricing.csv", "ratings.csv"]

for file in files:
    if not os.path.exists(file):
        print(f"{file} not found, skipping...")
        continue

    blob_name = f"bronze/{file}"
    with open(file, "rb") as data:
        container_client.upload_blob(name=blob_name, data=data, overwrite=True)

    print(f"Uploaded {file} → {blob_name}")

print("All files uploaded successfully!")