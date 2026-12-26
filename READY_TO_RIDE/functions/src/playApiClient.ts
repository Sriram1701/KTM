import { google } from 'googleapis';
import {
  PlayDeveloperApiClient,
  PlaySubscriptionV2Response,
} from './types';

export class GooglePlayApiClient implements PlayDeveloperApiClient {
  constructor(private readonly serviceAccountJson: string) {}

  private createPublisher() {
    const credentials = JSON.parse(this.serviceAccountJson) as {
      client_email: string;
      private_key: string;
    };
    const auth = new google.auth.GoogleAuth({
      credentials,
      scopes: ['https://www.googleapis.com/auth/androidpublisher'],
    });
    return google.androidpublisher({ version: 'v3', auth });
  }

  async getSubscriptionV2(
    packageName: string,
    purchaseToken: string
  ): Promise<PlaySubscriptionV2Response> {
    const publisher = this.createPublisher();
    const res = await publisher.purchases.subscriptionsv2.get({
      packageName,
      token: purchaseToken,
    });
    return res.data as PlaySubscriptionV2Response;
  }

  async acknowledgeSubscription(
    packageName: string,
    productId: string,
    purchaseToken: string
  ): Promise<void> {
    const publisher = this.createPublisher();
    await publisher.purchases.subscriptions.acknowledge({
      packageName,
      subscriptionId: productId,
      token: purchaseToken,
      requestBody: {},
    });
  }
}
