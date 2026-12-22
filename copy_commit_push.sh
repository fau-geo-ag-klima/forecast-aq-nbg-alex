#!/bin/sh

# first we copy the current csv to the upload folder in the git repo
cp /home/ubuntu/Data_R/R_test_data/ICON_D2_Nuernberg_Forecast.csv /home/ubuntu/Data_R/forecast-aq-nbg-alex/upload_data/

# generate current time stamp for the commit message
NOW=`date '+%F_%H:%M:%S'`

# set commit message and push to repo
cd /home/ubuntu/Data_R/forecast-aq-nbg-alex/
git commit -am "updated forecast data at ${NOW}"
git push