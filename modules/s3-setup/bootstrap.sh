#!/bin/bash
# bootstrap.sh - Install Python dependencies on EMR nodes

sudo python3 -m pip install --upgrade pip
sudo python3 -m pip install boto3 pandas matplotlib numpy
