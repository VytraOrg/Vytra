import { Types } from 'mongoose';
import { ShopsService } from './shops.service';

describe('ShopsService', () => {
  it('findByOwner queries both string and ObjectId variants when given a hex string ownerId', async () => {
    const ownerHex = new Types.ObjectId().toString();
    const expectedShop = { _id: new Types.ObjectId(), owner: new Types.ObjectId(ownerHex) };
    const exec = jest.fn().mockResolvedValue(expectedShop);
    const findOne = jest.fn().mockReturnValue({ exec });

    const service = new ShopsService({ findOne } as any, {} as any);
    const result = await service.findByOwner(ownerHex);

    expect(result).toBe(expectedShop);
    expect(findOne).toHaveBeenCalledTimes(1);
    const query = findOne.mock.calls[0][0];
    expect(query.owner.$in).toEqual(
      expect.arrayContaining([ownerHex, expect.any(Types.ObjectId)]),
    );
    expect(query.owner.$in[1].toString()).toBe(ownerHex);
  });
});

