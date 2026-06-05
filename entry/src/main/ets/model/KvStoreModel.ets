/*
 * Copyright (c) 2022 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { distributedKVStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[KvStoreModel]';
const STORE_ID = 'musicplayer_kvstore';

export class KvStoreModel {
  kvManager: distributedKVStore.KVManager | null = null;
  kvStore: distributedKVStore.SingleKVStore | null = null;
  private initPromise: Promise<void> | null = null;

  constructor() {
  }

  async createKvStore(): Promise<void> {
    if (this.kvStore) {
      return;
    }

    if (this.initPromise) {
      return this.initPromise;
    }

    this.initPromise = new Promise<void>((resolve, reject) => {
      try {
        let context = getContext();
        let kvManagerConfig: distributedKVStore.KVManagerConfig = {
          bundleName: 'ohos.samples.distributedmusicplayer',
          context: context
        };

        hilog.info(DOMAIN, TAG, 'createKVManager begin');
        this.kvManager = distributedKVStore.createKVManager(kvManagerConfig);

        let options: distributedKVStore.Options = {
          createIfMissing: true,
          encrypt: false,
          backup: false,
          autoSync: true,
          kvStoreType: distributedKVStore.KVStoreType.SINGLE_VERSION,
          securityLevel: distributedKVStore.SecurityLevel.S3
        };

        hilog.info(DOMAIN, TAG, 'getKVStore begin');
        this.kvManager.getKVStore<distributedKVStore.SingleKVStore>(STORE_ID, options)
          .then((store) => {
            hilog.info(DOMAIN, TAG, 'getKVStore success');
            this.kvStore = store;
            resolve();
          })
          .catch((err: BusinessError) => {
            hilog.error(DOMAIN, TAG, 'getKVStore failed: %{public}s', err.message);
            reject(err);
          });
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'createKVManager failed');
        reject(err);
      }
    });

    return this.initPromise;
  }

  async broadcastMessage(msg: string): Promise<void> {
    hilog.info(DOMAIN, TAG, 'broadcastMessage %{public}s', msg);
    let num = Math.random();
    await this.createKvStore();
    await this.put(msg, num);
  }

  async put(key: string, value: number): Promise<void> {
    hilog.info(DOMAIN, TAG, 'kvStore.put %{public}s', key);
    if (!this.kvStore) {
      return;
    }
    try {
      await this.kvStore.put(key, value);
      hilog.info(DOMAIN, TAG, 'kvStore.put success');
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'kvStore.put failed');
    }
  }

  async setOnMessageReceivedListener(msg: string, callback: () => void): Promise<void> {
    hilog.info(DOMAIN, TAG, 'setOnMessageReceivedListener %{public}s', msg);
    await this.createKvStore();
    if (!this.kvStore) {
      return;
    }

    hilog.info(DOMAIN, TAG, 'kvStore.on(dataChange) begin');
    this.kvStore.on('dataChange', distributedKVStore.SubscribeType.SUBSCRIBE_TYPE_ALL,
      (data: distributedKVStore.ChangeNotification) => {
        hilog.info(DOMAIN, TAG, 'dataChange, insert=%{public}d update=%{public}d',
          data.insertEntries.length, data.updateEntries.length);

        for (let i = 0; i < data.insertEntries.length; i++) {
          if (data.insertEntries[i].key === msg) {
            hilog.info(DOMAIN, TAG, 'insertEntries receive %{public}s', msg);
            callback();
            return;
          }
        }
        for (let i = 0; i < data.updateEntries.length; i++) {
          if (data.updateEntries[i].key === msg) {
            hilog.info(DOMAIN, TAG, 'updateEntries receive %{public}s', msg);
            callback();
            return;
          }
        }
      });
    hilog.info(DOMAIN, TAG, 'kvStore.on(dataChange) end');
  }
}
