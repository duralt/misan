# Servicio «avisos» de MiSan (entrega de avisos por la WhatsApp Cloud API oficial).
# Imagen pequeña: Python slim + psycopg (cliente de Postgres con su libpq incluida) y un solo archivo.
# El contexto de construcción es esta carpeta (en el servidor la deja crear_entorno.sh en <entorno>/avisos/).
FROM python:3.13-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

RUN pip install "psycopg[binary]==3.3.10"

WORKDIR /app
COPY avisos.py /app/avisos.py

# Sin root, y sin nada que escribir en disco.
USER 10001:10001
EXPOSE 8080
CMD ["python", "-I", "-u", "/app/avisos.py"]
