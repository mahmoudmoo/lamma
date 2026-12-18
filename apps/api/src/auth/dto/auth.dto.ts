import {
  GoogleSignInBodySchema,
  LoginBodySchema,
  RefreshBodySchema,
  RegisterBodySchema,
} from '@lamma/shared';

import { createZodDto } from '../../common/validation/zod-dto';

export class RegisterDto extends createZodDto(RegisterBodySchema) {}
export class LoginDto extends createZodDto(LoginBodySchema) {}
export class RefreshDto extends createZodDto(RefreshBodySchema) {}
export class GoogleSignInDto extends createZodDto(GoogleSignInBodySchema) {}
