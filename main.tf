#################################
# Provider
#################################

provider "aws" {
  region = "us-east-1"
}

#################################
# Lambda IAM Role
#################################

resource "aws_iam_role" "lambda_execution_role" {
  name = "terraform-lambda-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
      Effect = "Allow"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic_policy" {
  role       = aws_iam_role.lambda_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

#################################
# Create Lambda Python File
#################################

resource "local_file" "lambda_code" {
  filename = "lambda_function.py"

  content = <<EOF
import json

def lambda_handler(event, context):
    return {
        "statusCode": 200,
        "body": json.dumps({
            "message": "Hello from Terraform Lambda 2!"
        })
    }
EOF
}

#################################
# Zip Lambda Code
#################################

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = local_file.lambda_code.filename
  output_path = "lambda_function.zip"
}

#################################
# Lambda Function
#################################

resource "aws_lambda_function" "hello_lambda" {
  function_name = "terraform-hello-world"

  runtime = "python3.9"
  handler = "lambda_function.lambda_handler"

  role = aws_iam_role.lambda_execution_role.arn

  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
}

#################################
# API Gateway
#################################

resource "aws_api_gateway_rest_api" "hello_api" {
  name = "terraform-hello-api"
}

#################################
# API Resource
#################################

resource "aws_api_gateway_resource" "hello_resource" {
  rest_api_id = aws_api_gateway_rest_api.hello_api.id
  parent_id   = aws_api_gateway_rest_api.hello_api.root_resource_id
  path_part   = "hello"
}

#################################
# API Method
#################################

resource "aws_api_gateway_method" "hello_method" {
  rest_api_id   = aws_api_gateway_rest_api.hello_api.id
  resource_id   = aws_api_gateway_resource.hello_resource.id
  http_method   = "GET"
  authorization = "NONE"
}

#################################
# API Integration with Lambda
#################################

resource "aws_api_gateway_integration" "lambda_integration" {
  rest_api_id = aws_api_gateway_rest_api.hello_api.id
  resource_id = aws_api_gateway_resource.hello_resource.id
  http_method = aws_api_gateway_method.hello_method.http_method

  integration_http_method = "POST"
  type                    = "AWS_PROXY"

  uri = aws_lambda_function.hello_lambda.invoke_arn
}

#################################
# Allow API Gateway to Invoke Lambda
#################################

resource "aws_lambda_permission" "api_gateway_permission" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.hello_lambda.function_name
  principal     = "apigateway.amazonaws.com"

  # Important: This limits permission to just this API
  source_arn = "${aws_api_gateway_rest_api.hello_api.execution_arn}/*/*"
}

#################################
# API Deployment & Stage
#################################

resource "aws_api_gateway_deployment" "hello_deployment" {
  rest_api_id = aws_api_gateway_rest_api.hello_api.id

  # This block ensures that any change to the API triggers a new deployment
  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.hello_resource.id,
      aws_api_gateway_method.hello_method.id,
      aws_api_gateway_integration.lambda_integration.id,
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [aws_api_gateway_integration.lambda_integration]
}

resource "aws_api_gateway_stage" "hello_stage" {
  deployment_id = aws_api_gateway_deployment.hello_deployment.id
  rest_api_id   = aws_api_gateway_rest_api.hello_api.id
  stage_name    = "prod"
}

#################################
# Output API URL
#################################

output "api_url" {
  # URL is now derived from the Stage resource
  value = "${aws_api_gateway_stage.hello_stage.invoke_url}/hello"
}