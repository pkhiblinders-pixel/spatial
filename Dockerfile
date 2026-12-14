FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y colmap python3 python3-venv libgl1 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
RUN python3 -m venv /venv && /venv/bin/pip install --no-cache-dir fastapi==0.115.12 uvicorn==0.34.2
COPY index.html scan.html /app/
COPY Web /app/Web
COPY reconstruction /app/reconstruction
ENV AK_DATA=/data QT_QPA_PLATFORM=offscreen
EXPOSE 8000
CMD ["/venv/bin/uvicorn","reconstruction.server:app","--host","0.0.0.0","--port","8000"]
