"""File storage through the S3 API.

DigitalOcean Spaces (tier 1) and AWS S3 (tier 2) speak the same API,
so moving providers means changing env vars, not code.
"""

from functools import lru_cache

import boto3

from app.config import get_settings


@lru_cache
def _client():
    s = get_settings()
    return boto3.client(
        "s3",
        endpoint_url=s.s3_endpoint_url,  # None = real AWS S3
        region_name=s.s3_region,
        aws_access_key_id=s.s3_access_key_id.get_secret_value() if s.s3_access_key_id else None,
        aws_secret_access_key=(
            s.s3_secret_access_key.get_secret_value() if s.s3_secret_access_key else None
        ),
    )


def upload(key: str, data: bytes, content_type: str = "application/octet-stream") -> None:
    _client().put_object(
        Bucket=get_settings().s3_bucket, Key=key, Body=data, ContentType=content_type
    )


def signed_url(key: str, expires_seconds: int = 300) -> str:
    """Short-lived download link. Keep buckets private; hand out signed URLs instead."""
    return _client().generate_presigned_url(
        "get_object",
        Params={"Bucket": get_settings().s3_bucket, "Key": key},
        ExpiresIn=expires_seconds,
    )
