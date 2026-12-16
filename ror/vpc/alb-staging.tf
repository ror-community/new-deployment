module "alb-staging" {
  source                        = "terraform-aws-modules/alb/aws"
  version                       = "5.13.0"
  name                          = "lb-staging"
  load_balancer_type            = "application"
  security_groups               = [aws_security_group.lb_sg.id]
  access_logs = {
    bucket                      = aws_s3_bucket.logs.bucket
  }
  subnets                       = module.vpc.public_subnets
  tags                          = {"Environment" = "staging"}
  vpc_id                        = module.vpc.vpc_id
  idle_timeout                  = "240"
}

resource "aws_lb_listener" "alb-http-staging" {
  load_balancer_arn = module.alb-staging.this_lb_arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "alb-staging" {
  load_balancer_arn = module.alb-staging.this_lb_arn
  port              = "443"
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-2016-08"
  certificate_arn   = data.aws_acm_certificate.ror-staging.arn

  default_action {
    target_group_arn = data.aws_lb_target_group.api-staging.id
    type             = "forward"
  }
}

# Rule 1: Allow traffic that came through API Gateway (highest priority)
resource "aws_lb_listener_rule" "allow_api_gateway_staging" {
  listener_arn = aws_lb_listener.alb-staging.arn
  priority = 10

  action {
    type             = "forward"
    target_group_arn = data.aws_lb_target_group.api-staging.id
  }

  condition {
    host_header {
      values = ["api.staging.ror.org"]
    }
  }

  condition {
    http_header {
      http_header_name = "X-ROR-API-Gateway-Token"
      values = [var.api_gateway_token]
    }
  }
}

# Rule 2: Allow traffic with "indexdata" in the path
resource "aws_lb_listener_rule" "allow_indexdata_staging" {
  listener_arn = aws_lb_listener.alb-staging.arn
  priority = 20

  action {
    type             = "forward"
    target_group_arn = data.aws_lb_target_group.api-staging.id
  }

  condition {
    path_pattern {
      values = ["*indexdata*"]
    }
  }
}

# Rule 3: Allow traffic with "indexdatadump" in the path  
resource "aws_lb_listener_rule" "allow_indexdatadump_staging" {
  listener_arn = aws_lb_listener.alb-staging.arn
  priority = 30

  action {
    type             = "forward"
    target_group_arn = data.aws_lb_target_group.api-staging.id
  }

  condition {
    path_pattern {
      values = ["*indexdatadump*"]
    }
  }
}

# Rule 4: Allow traffic with "bulkupdate" in the path
resource "aws_lb_listener_rule" "allow_bulkupdate_staging" {
  listener_arn = aws_lb_listener.alb-staging.arn
  priority = 40

  action {
    type             = "forward"
    target_group_arn = data.aws_lb_target_group.api-staging.id
  }

  condition {
    path_pattern {
      values = ["*bulkupdate*"]
    }
  }
}

# Rule 5: Block API paths without proper authentication (return 403)
resource "aws_lb_listener_rule" "block_api_traffic_staging" {
  listener_arn = aws_lb_listener.alb-staging.arn
  priority = 90

  action {
    type = "fixed-response"
    fixed_response {
      content_type = "application/json"
      message_body = "{\"error\":\"Access denied\"}"
      status_code  = "403"
    }
  }
  
  condition {
    path_pattern {
      values = ["/v1/*", "/v2/*", "/organizations*", "/heartbeat*"]
    }
  }
}

resource "aws_lb_listener_rule" "redirect_www-staging" {
  listener_arn = aws_lb_listener.alb-staging.arn
  priority = 100

  action {
    type = "redirect"

    redirect {
      host        = "staging.ror.org"
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }

  condition {
    host_header {
      values = ["www.staging.ror.org"]
    }
  }
}

resource "aws_route53_record" "www-staging" {
    zone_id = data.aws_route53_zone.public.zone_id
    name = "www.staging.ror.org"
    type = "CNAME"
    ttl = var.ttl
    records = ["42ec83838affde82.vercel-dns-016.com."]
}

