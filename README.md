# CDNsun URL Signing for Bash

A Bash library for signing CDNsun URLs and paths.

## Requirements

Bash 5.2 or later, the OpenSSL command-line tool with MD5 and Base64 support, and iconv.

## Installation

Copy `url-signer.sh` into your application directory and source it as shown below.

## Configuration

Set `CDNSUN_CDN_DOMAIN` to your CDN domain without a scheme or path. The library reads your URL Signing Key from `CDNSUN_URL_SIGNING_KEY`. The scheme defaults to `https`. Set `CDNSUN_URL_SIGNING_SCHEME` to `http` to use HTTP.

## Usage

Call `cdnsun_sign_url` or `cdnsun_sign_hls_url` for a full URL, or `cdnsun_sign_path` or `cdnsun_sign_hls_path` for a path. Pass a file path followed by optional `name=value` arguments: `expires` (a positive UNIX timestamp in seconds), `ip` (an IPv4 address) or `encode_path` (set to `true` for a raw UTF-8 path instead of an already encoded path).

### Sign a URL

```bash
source ./url-signer.sh

CDNSUN_CDN_DOMAIN="cdn.mycompany.com"

cdnsun_sign_url "/images/photo.jpg"
```

### Sign a URL with expiration

```bash
cdnsun_sign_url "/images/photo.jpg" expires=2524647600
```

### Sign an HLS URL

```bash
cdnsun_sign_hls_url "/streams/live/playlist.m3u8"
```

### Sign an HLS URL with expiration

```bash
cdnsun_sign_hls_url "/streams/live/playlist.m3u8" expires=2524647600
```

## Error handling

On success, each function writes the signed URL or path to stdout and returns `0`. It returns `1` if signing fails or a dependency is unavailable, or `2` if the configuration, path or options are invalid. Errors produce no output.

## Documentation

[CDNsun URL Signing](https://cdnsun.com/knowledgebase/cdn-static/setting-a-url-signing-protect-your-cdn-content)
