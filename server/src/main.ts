import * as dns from 'dns';
dns.setServers(['8.8.8.8', '8.8.4.4']);

import { NestFactory } from '@nestjs/core';
import { ValidationPipe, VersioningType, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { SwaggerModule, DocumentBuilder } from '@nestjs/swagger';
import { AppModule } from './app.module';
import { AllExceptionsFilter } from './common/filters/all-exceptions.filter';
import compression from 'compression';
import helmet from 'helmet';
import { json, urlencoded, static as expressStatic } from 'express';
import * as path from 'path';

async function bootstrap() {
  const logger = new Logger('Bootstrap');
  const app = await NestFactory.create(AppModule);

  // Limit JSON/urlencoded payload size (multipart uploads are handled separately by Multer)
  app.use(json({ limit: '5mb' }));
  app.use(urlencoded({ limit: '5mb', extended: true }));

  // Serve Build Releases Portal & APK Downloads
  app.use('/releases', expressStatic(path.join(process.cwd(), '..', 'releases')));

  // 1. Security & Optimization
  app.use(
    helmet({
      crossOriginResourcePolicy: { policy: 'cross-origin' },
      contentSecurityPolicy: false,
    }),
  );
  const allowedOrigins = (process.env.ALLOWED_ORIGINS || '')
    .split(',')
    .map((o) => o.trim())
    .filter(Boolean);

  app.enableCors({
    origin: allowedOrigins.length > 0 ? allowedOrigins : true,
    credentials: true,
  });

  // 2. Global Prefix & Versioning
  app.setGlobalPrefix('api');
  app.enableVersioning({
    type: VersioningType.URI,
    defaultVersion: '1',
  });

  // 3. Global Filters & Pipes
  app.useGlobalFilters(new AllExceptionsFilter());
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      transform: true,
      forbidNonWhitelisted: true,
      transformOptions: {
        enableImplicitConversion: true,
      },
    }),
  );

  // Root health endpoint for uptime monitors (HEAD / and GET /)
  const httpAdapter = app.getHttpAdapter();
  httpAdapter.get('/', (_req: any, res: any) => {
    res.status(200).json({ status: 'ok', service: 'vytra-api' });
  });
  httpAdapter.head('/', (_req: any, res: any) => {
    res.status(200).end();
  });

  // 4. Swagger Documentation (disabled in production unless explicitly enabled; keep 200 OK for Render /docs health check)
  if (process.env.NODE_ENV !== 'production' || process.env.ENABLE_SWAGGER === 'true') {
    const config = new DocumentBuilder()
      .setTitle('Local Commerce API')
      .setDescription('The Enterprise-Grade Backend API for Local Commerce App')
      .setVersion('1.0')
      .addBearerAuth()
      .build();
    const document = SwaggerModule.createDocument(app, config);
    SwaggerModule.setup('docs', app, document);
  } else {
    app.getHttpAdapter().get('/docs', (_req: any, res: any) => {
      res.status(200).json({ status: 'ok' });
    });
  }

  const configService = app.get(ConfigService);

  const port =
    process.env.PORT ||
    configService.get<number>('PORT', 5001);

  logger.log(`PORT from env: ${process.env.PORT}`);

  await app.listen(Number(port), '0.0.0.0');

  logger.log(`🚀 Server running on port ${port}`);
  logger.log(`📝 Swagger documentation: /docs`);
}
bootstrap();
