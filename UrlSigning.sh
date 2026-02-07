#!/usr/bin/env bash

generate_signed_url() {
    local scheme="${1:-https}"
    local cdn_domain="$2"
    local file_path="${3:-}"
    local secret_key="${4:-}"
    local expiry_timestamp="${5:-}"
    local client_ip="${6:-}"
    local output_type="${7:-URL}"

    if [[ -z "$scheme" || -z "$cdn_domain" || -z "$file_path" || -z "$secret_key" ]]; then
        echo "All arguments scheme, cdnDomain, filePath, secretKey must be non-empty." >&2
        exit 1
    fi

    # NOTE: We adhere to ngx_secure_link_module hashing strategy
    # Ref: http://nginx.org/en/docs/http/ngx_http_secure_link_module.html#secure_link

    # 1. Setup Token Key
    # 1.1 Append leading slash if missing
    [[ "${file_path:0:1}" != '/' ]] && file_path="/${file_path}"
    # 1.2 Extract uri, ignore arguments
    if [[ "$file_path" == *'?'* ]]; then
        file_path="${file_path%%\?*}"
    fi
    # 1.3 Formulate the token key
    local token_key="${expiry_timestamp}${file_path}${secret_key}${client_ip}"

    # 2. Generate token (md5 raw binary -> base64 -> replace +/=/ )
    local token
    token=$(printf '%s' "$token_key" | openssl dgst -md5 -binary | base64 | tr '+/' '-_' | tr -d '=')

    # 3. Generate output based on type
    local expires_param=""
    local ip_param=""
    if [[ -n "$expiry_timestamp" || "$expiry_timestamp" == "0" ]]; then
        expires_param="&expires=${expiry_timestamp}"
    fi
    if [[ -n "$client_ip" ]]; then
        ip_param="&ip=${client_ip}"
    fi

    case "${output_type^^}" in
        PATH)
            echo "${file_path}?secure=${token}${expires_param}${ip_param}"
            ;;
        HLS_URL)
            echo "${scheme}://${cdn_domain}/secure=${token}${expires_param}${ip_param}${file_path}"
            ;;
        HLS_PATH)
            echo "/secure=${token}${expires_param}${ip_param}${file_path}"
            ;;
        URL|*)
            echo "${scheme}://${cdn_domain}${file_path}?secure=${token}${expires_param}${ip_param}"
            ;;
    esac
}

run_test() {
    local name="$1"
    local scheme="$2"
    local cdn_domain="$3"
    local file_path="$4"
    local secret_key="$5"
    local expiry_timestamp="$6"
    local client_ip="$7"
    local output_type="$8"
    local expected="$9"
    local index="${10}"

    echo "Running test ${index} (${name})..."
    echo "  CDN domain: ${cdn_domain}"
    echo "  File path:  ${file_path}"
    echo "  Expires:    ${expiry_timestamp}"
    echo "  IP:         ${client_ip}"
    echo "  Type:       ${output_type}"

    local cmd="$0 -r '${cdn_domain}' -p '${file_path}' -k '${secret_key}'"
    [[ "$scheme" != "https" ]] && cmd="${cmd} -s '${scheme}'"
    [[ -n "$expiry_timestamp" ]] && cmd="${cmd} -e '${expiry_timestamp}'"
    [[ -n "$client_ip" ]] && cmd="${cmd} -i '${client_ip}'"
    [[ "$output_type" != "URL" ]] && cmd="${cmd} -t '${output_type}'"
    echo "  CLI cmd:    ${cmd}"

    local actual
    actual=$(generate_signed_url "$scheme" "$cdn_domain" "$file_path" "$secret_key" "$expiry_timestamp" "$client_ip" "$output_type")
    echo "  Expected:   ${expected}"
    echo "  Actual:     ${actual}"

    if [[ "$actual" == "$expected" ]]; then
        echo "  RESULT:     OK"
    else
        echo "  RESULT:     FAILED"
        failures+=("$index|$name|$expected|$actual")
    fi
    echo ""
}

run_tests() {
    local failures=()
    run_test "Token with expiration time" "https" "cdn.mycompany.com" "/images/photo.jpg" "jfXNDdkOp2" "2524647600" "" "URL" \
        "https://cdn.mycompany.com/images/photo.jpg?secure=2pyoHHAAMh6nuyUG_udsrQ&expires=2524647600" 0
    run_test "Token with expiration time and IP" "https" "cdn.mycompany.com" "/images/photo.jpg" "jfXNDdkOp2" "2524647600" "1.2.3.4" "URL" \
        "https://cdn.mycompany.com/images/photo.jpg?secure=SV784v0XUxSqcR9iHgC83w&expires=2524647600&ip=1.2.3.4" 1
    run_test "Token without expiration time or IP" "https" "cdn.mycompany.com" "/images/photo.jpg" "jfXNDdkOp2" "" "" "URL" \
        "https://cdn.mycompany.com/images/photo.jpg?secure=2s8dEHLINBQiTO_wVWFkxQ" 2
    run_test "Token with expiration time for HLS URL" "https" "cdn.mycompany.com" "/live/mystream.m3u8" "jfXNDdkOp2" "2524647600" "" "HLS_URL" \
        "https://cdn.mycompany.com/secure=CXITd76v_DDnSmAvgOXzAg&expires=2524647600/live/mystream.m3u8" 3

    if [[ ${#failures[@]} -eq 0 ]]; then
        echo "All tests passed."
        return 0
    fi
    echo "Some tests failed:"
    for f in "${failures[@]}"; do
        IFS='|' read -r idx name exp act <<< "$f"
        echo "- Test ${idx} (${name}) failed."
        echo "  Expected: ${exp}"
        echo "  Actual:   ${act}"
    done
    return 1
}

r=""
p=""
k=""
s="https"
e=""
i=""
t="URL"
run_tests_flag=0

while getopts "r:p:k:s:e:i:t:x" opt; do
    case "$opt" in
        r) r="$OPTARG" ;;
        p) p="$OPTARG" ;;
        k) k="$OPTARG" ;;
        s) s="$OPTARG" ;;
        e) e="$OPTARG" ;;
        i) i="$OPTARG" ;;
        t) t="$OPTARG" ;;
        x) run_tests_flag=1 ;;
        *) exit 1 ;;
    esac
done

if [[ "$run_tests_flag" -eq 1 ]]; then
    run_tests
    exit $?
fi

generate_signed_url "$s" "$r" "$p" "$k" "$e" "$i" "$t"
