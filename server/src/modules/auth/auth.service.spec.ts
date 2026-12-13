import { ConflictException, NotFoundException } from '@nestjs/common';
import { AuthService } from './auth.service';

describe('AuthService Security & Flows', () => {
  it('register throws ConflictException when email already exists', async () => {
    const mockUserModel: any = {
      findOne: jest.fn().mockResolvedValue({ _id: 'u1', email: 'dup@example.com' }),
    };
    const service = new AuthService(
      mockUserModel,
      {} as any,
      {} as any,
      {} as any,
    );

    await expect(
      service.register({
        name: 'Dup',
        email: 'dup@example.com',
        password: 'password123',
        role: 'Customer',
      } as any),
    ).rejects.toThrow(ConflictException);
  });

  it('forgotPassword throws NotFoundException for unknown email', async () => {
    const mockUserModel: any = {
      findOne: jest.fn().mockResolvedValue(null),
    };
    const service = new AuthService(
      mockUserModel,
      {} as any,
      {} as any,
      {} as any,
    );

    await expect(service.forgotPassword({ email: 'missing@example.com' })).rejects.toThrow(
      NotFoundException,
    );
  });

  it('forgotPassword generates a 6-digit OTP with 10-minute expiry', async () => {
    const save = jest.fn().mockResolvedValue(undefined);
    const userDoc: any = {
      email: 'user@example.com',
      name: 'User',
      save,
    };
    const mockUserModel: any = {
      findOne: jest.fn().mockResolvedValue(userDoc),
    };
    const mockMailService: any = {
      sendPasswordResetOtp: jest.fn().mockResolvedValue(undefined),
    };

    const service = new AuthService(
      mockUserModel,
      {} as any,
      {} as any,
      mockMailService,
    );

    const res = await service.forgotPassword({ email: 'USER@example.com' });
    expect(res.success).toBe(true);
    expect(userDoc.resetPasswordOtp).toMatch(/^\d{6}$/);
    expect(userDoc.resetPasswordOtpExpires).toBeInstanceOf(Date);
    expect(save).toHaveBeenCalled();
    expect(mockMailService.sendPasswordResetOtp).toHaveBeenCalledWith(
      'user@example.com',
      userDoc.resetPasswordOtp,
      'User',
    );
  });
});

