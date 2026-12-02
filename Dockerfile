# AFTER: production-grade image.
# - pinned slim base (same tag as the build uses; pin the digest too in a real bank)
# - multi-stage: build tools stay in the builder stage
# - dependencies before code, so code changes reuse the cached dependency layer
# - non-root user, no secrets, all config through environment variables

FROM public.ecr.aws/docker/library/python:3.12.8-slim-bookworm AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM public.ecr.aws/docker/library/python:3.12.8-slim-bookworm
ARG APP_VERSION=dev
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_VERSION=${APP_VERSION}
RUN groupadd --gid 10001 app && useradd --uid 10001 --gid app --no-create-home --shell /usr/sbin/nologin app
WORKDIR /app
COPY --from=builder /install /usr/local
COPY app/ ./app/
USER 10001
EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
