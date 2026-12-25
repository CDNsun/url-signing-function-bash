# CDNsun URL Signing for Bash 2.0.0

cdnsun_sign_url()      { _cdnsun_sign url "$@"; }
cdnsun_sign_path()     { _cdnsun_sign path "$@"; }
cdnsun_sign_hls_url()  { _cdnsun_sign hls_url "$@"; }
cdnsun_sign_hls_path() { _cdnsun_sign hls_path "$@"; }

_cdnsun_sign() (
    # Keep shell settings and signing state local to this call.
    set +a +x
    set -o pipefail
    shopt -u nocasematch localvar_inherit
    export -n CDNSUN_URL_SIGNING_KEY || return 1
    local LC_ALL=C mode=$1 domain=${CDNSUN_CDN_DOMAIN-} scheme=${CDNSUN_URL_SIGNING_SCHEME-https}
    local origin='' expires='' ip='' encode_path='' option octet
    local path query='' fragment='' params name decoded byte i encoded='' signed_path token auth

    [[ $domain =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.?$ && -n ${CDNSUN_URL_SIGNING_KEY-} ]] || return 2
    case $scheme in
        http|HTTP|https|HTTPS) ;;
        *) return 2 ;;
    esac
    if [[ $mode == *url ]]; then origin="${scheme,,}://$domain"; fi

    (( $# >= 2 )) || return 2
    path=$2
    shift 2
    for option in "$@"; do
        case $option in
            expires=*)
                [[ -z $expires ]] || return 2
                expires=${option#*=}
                [[ $expires =~ ^[1-9][0-9]*$ ]] || return 2
                ;;
            ip=*)
                [[ -z $ip ]] || return 2
                ip=${option#*=}
                [[ $ip =~ ^(0|[1-9][0-9]{0,2})(\.(0|[1-9][0-9]{0,2})){3}$ ]] || return 2
                local IFS=.
                for octet in $ip; do
                    (( octet <= 255 )) || return 2
                done
                ;;
            encode_path=*)
                [[ -z $encode_path ]] || return 2
                encode_path=${option#*=}
                [[ $encode_path == true || $encode_path == false ]] || return 2
                ;;
            *) return 2 ;;
        esac
    done

    if [[ $encode_path != true ]]; then
        if [[ $path == *'#'* ]]; then
            fragment="#${path#*#}"
            path=${path%%#*}
        fi
        if [[ $path == *'?'* ]]; then
            params=${path#*\?}
            query="?$params"
            path=${path%%\?*}
            while [[ -n $params ]]; do
                name=${params%%&*}
                name=${name%%=*}
                # Only ASCII letters can form a reserved name. Never rewrite the query.
                decoded=''
                while [[ $name =~ ^([^%]*)%([4-7][0-9a-fA-F])(.*)$ ]]; do
                    printf -v byte '%b' "\x${BASH_REMATCH[2]}"
                    decoded+="${BASH_REMATCH[1]}$byte"
                    name=${BASH_REMATCH[3]}
                done
                case ${decoded,,}${name,,} in
                    secure|expires|ip) return 2 ;;
                esac
                [[ $params == *'&'* ]] || break
                params=${params#*&}
            done
        fi
    fi

    [[ -n $path && ! $path =~ ^[A-Za-z][A-Za-z0-9+.-]*: ]] || return 2
    [[ $path == /* ]] || path="/$path"
    [[ $path != *//* && $path != */ && ! $path =~ /\.{1,2}(/|$) ]] || return 2
    if [[ $encode_path == true ]]; then
        # Convert only for validation. Encode the original UTF-8 bytes under LC_ALL=C.
        if ! printf '%s' "$path" | command iconv -f UTF-8 -t UTF-16BE >/dev/null; then
            command iconv -f UTF-8 -t UTF-16BE </dev/null >/dev/null || return 1
            return 2
        fi
        for ((i = 0; i < ${#path}; i++)); do
            byte=${path:i:1}
            case $byte in
                [A-Za-z0-9._~/-]) encoded+=$byte ;;
                *) printf -v byte '%%%02X' "'$byte"; encoded+=$byte ;;
            esac
        done
        path=$encoded
    else
        local valid_path="^([A-Za-z0-9._~!\$&'()*+,;=:@/-]|%[0-9A-Fa-f]{2})+$"
        [[ $path =~ $valid_path && ! $path =~ /(\.|%2[eE]){1,2}(/|$) ]] || return 2
    fi

    signed_path=$path
    if [[ $mode == hls_* ]]; then
        signed_path=${path%/*}
        [[ -n $signed_path ]] || signed_path=/
    fi
    # Feed the key through a pipe, never as an external command argument.
    token=$(printf '%s' "$expires" "$signed_path" "$CDNSUN_URL_SIGNING_KEY" "$ip" |
        command openssl dgst -md5 -binary | command openssl base64 -A) || return 1
    [[ $token =~ ^[A-Za-z0-9+/]{22}==$ ]] || return 1
    token=${token%==}
    token=${token//+/-}
    auth="secure=${token//\//_}"
    if [[ -n $expires ]]; then auth+="&expires=$expires"; fi
    if [[ -n $ip ]]; then auth+="&ip=$ip"; fi

    if [[ $mode == hls_* ]]; then
        printf '%s\n' "$origin/$auth$path$query$fragment"
    else
        case $query in
            '') query='?' ;;
            '?'|*'&') ;;
            *) query+='&' ;;
        esac
        printf '%s\n' "$origin$path$query$auth$fragment"
    fi
) 2>/dev/null
