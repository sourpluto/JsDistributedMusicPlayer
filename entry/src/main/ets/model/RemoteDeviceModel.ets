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

import { distributedDeviceManager } from '@kit.DistributedServiceKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[RemoteDeviceModel]';

export interface DeviceItem {
  name: string;
  id: string;
}

export class RemoteDeviceModel {
  deviceList: distributedDeviceManager.DeviceBasicInfo[] = [];
  discoverList: distributedDeviceManager.DeviceBasicInfo[] = [];
  callback: (() => void) | null = null;
  authCallback: (() => void) | null = null;
  private deviceManager: distributedDeviceManager.DeviceManager | null = null;
  private deviceStateCallback: ((data: DeviceStateData) => void) | null = null;
  private discoverCallback: ((data: DiscoverData) => void) | null = null;

  constructor() {
  }

  registerDeviceListCallback(callback: () => void): void {
    hilog.info(DOMAIN, TAG, 'registerDeviceListCallback begin');
    this.callback = callback;
    try {
      this.deviceManager = distributedDeviceManager.createDeviceManager('ohos.samples.distributedmusicplayer');
      hilog.info(DOMAIN, TAG, 'createDeviceManager success');
    } catch (err) {
      let e: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'createDeviceManager failed, code: %{public}d, message: %{public}s', e.code, e.message);
      if (this.callback) {
        this.callback();
      }
      return;
    }

    // Get trusted device list
    try {
      let list = this.deviceManager.getAvailableDeviceListSync();
      hilog.info(DOMAIN, TAG, 'getAvailableDeviceListSync, count=%{public}d', list.length);
      this.deviceList = list;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getAvailableDeviceListSync failed');
    }

    if (this.callback) {
      this.callback();
    }

    // Register device state change listener
    this.deviceStateCallback = (data: DeviceStateData) => {
      hilog.info(DOMAIN, TAG, 'deviceStateChange action=%{public}d', data.action);
      switch (data.action) {
        case distributedDeviceManager.DeviceStateChange.AVAILABLE:
          // Device online
          let found = false;
          for (let i = 0; i < this.deviceList.length; i++) {
            if (this.deviceList[i].deviceId === data.device.deviceId) {
              this.deviceList[i] = data.device;
              found = true;
              break;
            }
          }
          if (!found) {
            this.deviceList.push(data.device);
          }
          hilog.info(DOMAIN, TAG, 'device online, count=%{public}d', this.deviceList.length);
          if (this.callback) {
            this.callback();
          }
          if (this.authCallback) {
            this.authCallback();
            this.authCallback = null;
          }
          break;
        case distributedDeviceManager.DeviceStateChange.UNAVAILABLE:
          // Device offline
          let newList: distributedDeviceManager.DeviceBasicInfo[] = [];
          for (let i = 0; i < this.deviceList.length; i++) {
            if (this.deviceList[i].deviceId !== data.device.deviceId) {
              newList.push(this.deviceList[i]);
            }
          }
          this.deviceList = newList;
          hilog.info(DOMAIN, TAG, 'device offline, count=%{public}d', this.deviceList.length);
          if (this.callback) {
            this.callback();
          }
          break;
        default:
          break;
      }
    };

    this.deviceManager.on('deviceStateChange', this.deviceStateCallback);

    // Register device discovery listener
    this.discoverCallback = (data: DiscoverData) => {
      hilog.info(DOMAIN, TAG, 'discoverSuccess device=%{public}s', data.device.deviceName);
      let exists = false;
      for (let i = 0; i < this.discoverList.length; i++) {
        if (this.discoverList[i].deviceId === data.device.deviceId) {
          exists = true;
          break;
        }
      }
      if (!exists) {
        this.discoverList.push(data.device);
        if (this.callback) {
          this.callback();
        }
      }
    };

    this.deviceManager.on('discoverSuccess', this.discoverCallback);

    // Register discover failure listener
    this.deviceManager.on('discoverFailure', (data: DiscoverFailureData) => {
      hilog.info(DOMAIN, TAG, 'discoverFailure reason=%{public}d', data.reason);
    });

    // Start device discovery
    try {
      let discoverParam: Record<string, number> = {
        'discoverTargetType': 1
      };
      let filterOptions: Record<string, number> = {
        'availableStatus': 0
      };
      this.deviceManager.startDiscovering(discoverParam, filterOptions);
      hilog.info(DOMAIN, TAG, 'startDiscovering success');
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'startDiscovering failed');
    }
  }

  authDevice(deviceId: string, callback: () => void): void {
    hilog.info(DOMAIN, TAG, 'authDevice %{public}s', deviceId);
    if (!this.deviceManager) {
      return;
    }

    for (let i = 0; i < this.discoverList.length; i++) {
      if (this.discoverList[i].deviceId === deviceId) {
        let bindParam: Record<string, string | number> = {
          'bindType': 1,
          'targetPkgName': 'ohos.samples.distributedmusicplayer',
          'appName': 'Music',
          'appOperation': 'Music player application',
          'customDescription': ''
        };

        try {
          this.deviceManager.bindTarget(deviceId, bindParam, (err: BusinessError, data: object) => {
            if (err) {
              hilog.error(DOMAIN, TAG, 'bindTarget failed, code: %{public}d', err.code);
              this.authCallback = null;
            } else {
              hilog.info(DOMAIN, TAG, 'bindTarget success');
              this.authCallback = callback;
            }
          });
        } catch (err) {
          hilog.error(DOMAIN, TAG, 'bindTarget exception');
        }
        return;
      }
    }
  }

  unregisterDeviceListCallback(): void {
    hilog.info(DOMAIN, TAG, 'unregisterDeviceListCallback');
    if (!this.deviceManager) {
      return;
    }
    try {
      this.deviceManager.stopDiscovering();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'stopDiscovering failed');
    }
    if (this.deviceStateCallback) {
      this.deviceManager.off('deviceStateChange', this.deviceStateCallback);
    }
    if (this.discoverCallback) {
      this.deviceManager.off('discoverSuccess', this.discoverCallback);
    }
    this.deviceManager.off('discoverFailure');
    this.deviceList = [];
    this.discoverList = [];
  }

  getDeviceItemList(): DeviceItem[] {
    let list: DeviceItem[] = [];
    list.push({ name: 'Local device', id: 'localhost' });

    let sourceList = this.discoverList.length > 0 ? this.discoverList : this.deviceList;
    for (let i = 0; i < sourceList.length; i++) {
      list.push({
        name: sourceList[i].deviceName,
        id: sourceList[i].deviceId
      });
    }
    return list;
  }
}

interface DeviceStateData {
  action: distributedDeviceManager.DeviceStateChange;
  device: distributedDeviceManager.DeviceBasicInfo;
}

interface DiscoverData {
  device: distributedDeviceManager.DeviceBasicInfo;
}

interface DiscoverFailureData {
  reason: number;
}
