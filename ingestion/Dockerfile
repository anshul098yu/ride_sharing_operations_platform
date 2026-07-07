FROM python:3.9

WORKDIR /app

COPY upload_trips.py .
COPY trips.csv .
COPY drivers.csv .
COPY pricing.csv .
COPY ratings.csv .

RUN pip install azure-storage-blob

CMD ["python", "upload_trips.py"]