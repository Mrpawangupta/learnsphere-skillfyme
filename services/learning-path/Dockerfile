FROM python:3.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir --default-timeout=100 --retries 10 -r requirements.txt
COPY src ./src
ENV PYTHONPATH=/app
EXPOSE 9102
CMD ["uvicorn", "src.main:app", "--host", "0.0.0.0", "--port", "9102"]
