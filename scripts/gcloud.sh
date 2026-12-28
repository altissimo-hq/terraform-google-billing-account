#!/usr/bin/env bash
#
# This script is a wrapper around the gcloud command that returns the output as a JSON string.
#
# Example usage: ./gcloud.sh ./path/to/gcloud --project my-project compute instances list
#

# define the command to run
CMD="${*} --format=json"

# compact the output so large responses don't hit "Argument list too long"
${CMD} | jq -c | jq -R '{"data": .}'
