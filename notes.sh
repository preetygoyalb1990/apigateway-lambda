sudo mkdir -p /tmp/code
cd /tmp/code
git clone https://github.com/preetygoyalb1990/apigateway-lambda.git
cd apigateway-lambda
terraform init
terraform apply --auto-approve

to pull latest changes from github
==============
cd /tmp/code/apigateway-lambda
git pull origin main