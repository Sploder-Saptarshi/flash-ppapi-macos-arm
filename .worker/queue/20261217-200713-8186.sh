c=$(find . -name core.bundle -type f | head -1); strings -a "$c" | grep -i -E "externalinterface|__flash__|callFunction|addCallback|invoke.*name=|NPN_|PPB_|javascript:" | sort -u | head -50
