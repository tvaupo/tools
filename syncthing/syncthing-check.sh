#!/bin/bash

# Syncthing Device Last Seen Checker with Pushover Notifications

# Configuration
SYNCTHING_API_URL="http://localhost:8384"
SYNCTHING_DISPLAY_URL="https://syncthing.example.com"
API_KEY="YOUR_API_KEY_HERE"

# Array of device IDs to check with custom names
declare -A DEVICES
DEVICES["DEVICE_ID_1"]="My Laptop"
DEVICES["DEVICE_ID_2"]="Home Server"
DEVICES["DEVICE_ID_3"]="Backup NAS"

# Pushover configuration
PUSHOVER_USER_KEY="YOUR_PUSHOVER_USER_KEY"
PUSHOVER_API_TOKEN="YOUR_PUSHOVER_API_TOKEN"

# Threshold in days (30 days = 1 month)
THRESHOLD_DAYS=30

# Function to send Pushover notification
send_pushover() {
    local message="$1"
    local priority="${2:-0}"  # Default priority is 0 (normal)
    
    curl -s \
        --form-string "token=$PUSHOVER_API_TOKEN" \
        --form-string "user=$PUSHOVER_USER_KEY" \
        --form-string "message=$message" \
        --form-string "html=1" \
        --form-string "priority=$priority" \
        --form-string "url=$SYNCTHING_DISPLAY_URL" \
        --form-string "url_title=Open Syncthing" \
        https://api.pushover.net/1/messages.json
}

# Get current timestamp
CURRENT_TIME=$(date +%s)

# Call Syncthing API once
RESPONSE=$(curl -s -X GET \
  -H "X-API-Key: $API_KEY" \
  "$SYNCTHING_API_URL/rest/stats/device")

# Track if any device failed
ANY_FAILED=0
MESSAGE=""
WARNING_DEVICES=""
OK_DEVICES=""

# Check each device
for DEVICE_ID in "${!DEVICES[@]}"; do
    DEVICE_NAME="${DEVICES[$DEVICE_ID]}"
    
    # Extract lastSeen for the specific device
    LAST_SEEN=$(echo "$RESPONSE" | jq -r ".\"$DEVICE_ID\".lastSeen" 2>/dev/null)

    if [ -z "$LAST_SEEN" ] || [ "$LAST_SEEN" == "null" ]; then
        MESSAGE="${MESSAGE}<font color=\"#ff0000\">Error: Could not retrieve lastSeen for device $DEVICE_NAME</font><br>"
        ANY_FAILED=1
        continue
    fi

    # Parse lastSeen timestamp (ISO 8601 format)
    LAST_SEEN_TIMESTAMP=$(date -d "$LAST_SEEN" +%s 2>/dev/null)

    if [ $? -ne 0 ]; then
        MESSAGE="${MESSAGE}<font color=\"#ff0000\">Error: Failed to parse lastSeen timestamp for device $DEVICE_NAME</font><br>"
        ANY_FAILED=1
        continue
    fi

    # Calculate difference in days
    TIME_DIFF=$((CURRENT_TIME - LAST_SEEN_TIMESTAMP))
    DAYS_AGO=$((TIME_DIFF / 86400))

    # Check if older than threshold
    if [ $DAYS_AGO -gt $THRESHOLD_DAYS ]; then
        WARNING_DEVICES="${WARNING_DEVICES}<font color=\"#ff9900\"><b>$DEVICE_NAME:</b> $DAYS_AGO days ago</font><br>"
        ANY_FAILED=1
    else
        OK_DEVICES="${OK_DEVICES}<font color=\"#00cc00\"><b>$DEVICE_NAME:</b> $DAYS_AGO days ago</font><br>"
    fi
done

# Build final message
if [ -n "$WARNING_DEVICES" ]; then
    MESSAGE="${MESSAGE}<b>Devices not seen in over $THRESHOLD_DAYS days:</b><br>${WARNING_DEVICES}"
fi

if [ -n "$OK_DEVICES" ]; then
    MESSAGE="${MESSAGE}<br><b>Devices OK:</b><br>${OK_DEVICES}"
fi

# Send single notification
if [ -n "$MESSAGE" ]; then
    PRIORITY=0
    if [ $ANY_FAILED -eq 1 ]; then
        PRIORITY=1
    fi
    send_pushover "$MESSAGE" $PRIORITY
fi

exit $ANY_FAILED