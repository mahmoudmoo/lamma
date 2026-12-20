import { HttpStatus } from '@nestjs/common';

import {
  FriendRequestBoxQueryDto,
  FriendRequestIdParamDto,
  FriendUserIdParamDto,
  SendFriendRequestDto,
  UserSearchQueryDto,
} from './dto/friends.dto';
import { FriendsController } from './friends.controller';

import type { FriendsService } from './friends.service';
import type { Response } from 'express';

const principal = { userId: '11111111-1111-4111-8111-111111111111' };
const OTHER = '22222222-2222-4222-8222-222222222222';
const REQUEST_ID = '33333333-3333-4333-8333-333333333333';

function setup() {
  const service = {
    search: jest.fn().mockResolvedValue([]),
    sendRequest: jest.fn(),
    listRequests: jest.fn().mockResolvedValue([]),
    accept: jest.fn().mockResolvedValue({ id: OTHER }),
    decline: jest.fn().mockResolvedValue(undefined),
    cancel: jest.fn().mockResolvedValue(undefined),
    listFriends: jest.fn().mockResolvedValue([]),
    removeFriend: jest.fn().mockResolvedValue(undefined),
  };
  const response = { status: jest.fn() };
  return {
    service,
    response,
    controller: new FriendsController(service as unknown as FriendsService),
  };
}

describe('FriendsController (unit)', () => {
  it('passes the validated input and the token user to the service', async () => {
    const { controller, service } = setup();

    await controller.search(principal, Object.assign(new UserSearchQueryDto(), { q: 'no' }));
    await controller.listRequests(
      principal,
      Object.assign(new FriendRequestBoxQueryDto(), { box: 'incoming' as const }),
    );
    const params = Object.assign(new FriendRequestIdParamDto(), { id: REQUEST_ID });
    await controller.accept(principal, params);
    await controller.decline(principal, params);
    await controller.cancel(principal, params);
    await controller.listFriends(principal);
    await controller.removeFriend(
      principal,
      Object.assign(new FriendUserIdParamDto(), { userId: OTHER }),
    );

    expect(service.search).toHaveBeenCalledWith(principal, 'no');
    expect(service.listRequests).toHaveBeenCalledWith(principal, 'incoming');
    expect(service.accept).toHaveBeenCalledWith(principal, REQUEST_ID);
    expect(service.decline).toHaveBeenCalledWith(principal, REQUEST_ID);
    expect(service.cancel).toHaveBeenCalledWith(principal, REQUEST_ID);
    expect(service.listFriends).toHaveBeenCalledWith(principal);
    expect(service.removeFriend).toHaveBeenCalledWith(principal, OTHER);
  });

  it('answers 201 for a new request and 200 when it became a friendship', async () => {
    const { controller, service, response } = setup();
    service.sendRequest.mockResolvedValueOnce({ status: 'PENDING' });
    service.sendRequest.mockResolvedValueOnce({ status: 'ACCEPTED' });

    const body = Object.assign(new SendFriendRequestDto(), { toUserId: OTHER });
    await controller.send(principal, body, response as unknown as Response);
    await controller.send(principal, body, response as unknown as Response);

    expect(service.sendRequest).toHaveBeenCalledWith(principal, OTHER);
    expect(response.status.mock.calls).toEqual([[HttpStatus.CREATED], [HttpStatus.OK]]);
  });
});
